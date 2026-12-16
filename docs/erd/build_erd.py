"""Editable ERD model and reproducible white-background vector PDF/SVG build.
Requires Graphviz, reportlab and pypdf. Run from any working directory.
Selected attributes only: SQL remains the authoritative full data dictionary.
"""
from pathlib import Path
from html import escape
import json, subprocess, io
from reportlab.pdfgen import canvas
from reportlab.lib.pagesizes import A3, landscape
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from pypdf import PdfReader, PdfWriter, Transformation

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'docs/erd/diagrams'
PDF = ROOT / 'output/pdf/Hair_Fix_Salon_Final_ERD.pdf'
OUT.mkdir(parents=True, exist_ok=True)
PDF.parent.mkdir(parents=True, exist_ok=True)
nodes = {}
def n(name, *fields):
    nodes[name] = list(fields)
    return name
def e(parent, child, label, kind='fk'):
    return (parent, child, label, kind)
pages=[]
def page(title, names, edges, note):
    pages.append((title,names,edges,note))

n('Role','PK RoleID','UQ RoleName')
n('UserAccount','PK UserID','FK RoleID','UQ Email','PasswordHash; AccountStatus','FirstName; LastName')
n('Customer','PK CustomerID','FK / UQ UserID','Phone; ContactPreference','ProfileStatus')
n('Staff','PK StaffID','FK / UQ UserID','FK LocationID','Specialty; ActiveFlag')
n('Location','PK LocationID','SalonName; City; StateCode','Region; TimeZone; ActiveFlag')
n('WebSession','PK SessionHash','FK UserID (delete cascade)','CsrfToken; AuthVersion','CreatedAt; ExpiresAt')
n('Service','PK ServiceID','UQ ServiceName','CurrentPrice; DurationMinutes','ActiveFlag')
n('ServiceCost','PK ServiceCostID','FK ServiceID','CostAmount; EffectiveFrom; EffectiveTo','UQ (ServiceID, EffectiveFrom)','UQ CurrentServiceID [generated]')
n('StaffService','PK / FK (StaffID, ServiceID)','IsActive; AssignedAt')
n('StaffSchedule','PK ScheduleID; FK StaffID','ScheduleType; DayOfWeek; ScheduleDate','StartTime; EndTime','EffectiveStartDate; EffectiveEndDate')
page('01 | Accounts, locations and service qualifications',
 ['Role','UserAccount','Customer','Staff','Location','WebSession','Service','ServiceCost','StaffService','StaffSchedule'],
 [e('Role','UserAccount','1 : 0..N | RoleID'),e('UserAccount','Customer','1 : 0..1 | UserID'),e('UserAccount','Staff','1 : 0..1 | UserID'),e('UserAccount','WebSession','1 : 0..N | UserID'),e('Location','Staff','1 : 0..N | LocationID'),e('Staff','StaffService','1 : 0..N | StaffID'),e('Service','StaffService','1 : 0..N | ServiceID'),e('Service','ServiceCost','1 : 0..N | ServiceID'),e('Staff','StaffSchedule','1 : 0..N | StaffID')],
 'MySQL ODS. Customer and Staff are separate optional account profiles; SQL does not enforce their mutual exclusion.')
n('AppointmentStatus','PK StatusID','UQ StatusName; UQ SortOrder','IsFinal')
n('AppointmentStatusTransition','PK / FK (FromStatusID, ToStatusID)','CustomerAllowed; StaffAllowed','AdministratorAllowed; RequiresReason')
n('Appointment','PK AppointmentID','FK CustomerID; StaffID; ServiceID','FK LocationID; StatusID','StartDateTime; EndDateTime','BookedPrice; BookedCost','BookedDurationMinutes; Notes')
n('PaymentMethod','PK PaymentMethodID','UQ MethodName; ActiveFlag')
n('PaymentTransaction','PK TransactionID','FK AppointmentID; PaymentMethodID','FK RecordedByUserID','UQ ExternalReference [nullable]','Amount; TransactionType; PaymentStatus','TransactionDate')
page('02 | Appointments, workflow and payments',
 ['Customer','Staff','Service','Location','AppointmentStatus','AppointmentStatusTransition','Appointment','PaymentTransaction','PaymentMethod','UserAccount'],
 [e(x,'Appointment','1 : 0..N | '+key) for x,key in [('Customer','CustomerID'),('Staff','StaffID'),('Service','ServiceID'),('Location','LocationID'),('AppointmentStatus','StatusID')]]+
 [e('AppointmentStatus','AppointmentStatusTransition','1 : 0..N | FromStatusID'),e('AppointmentStatus','AppointmentStatusTransition','1 : 0..N | ToStatusID'),e('Appointment','PaymentTransaction','1 : 0..N | AppointmentID'),e('PaymentMethod','PaymentTransaction','1 : 0..N | PaymentMethodID'),e('UserAccount','PaymentTransaction','1 : 0..N | RecordedByUserID')],
 'One service and one stylist per appointment. Payment FKs and external-reference uniqueness are enforced by migration 005.')
n('AppointmentHistory','PK HistoryID','FK AppointmentID; ChangedByUserID','FK PreviousStatusID; NewStatusID [nullable]','FK PreviousStaffID; NewStaffID [nullable]','FK PreviousServiceID; NewServiceID [nullable]','EventType; ChangedAt; Reason; RequestID','Previous/New start and end timestamps')
page('03 | Appointment event history and corrections',
 ['Appointment','UserAccount','AppointmentStatus','Staff','Service','AppointmentHistory'],
 [e('Appointment','AppointmentHistory','1 : 0..N | AppointmentID'),e('UserAccount','AppointmentHistory','1 : 0..N | ChangedByUserID')]+
 [e(p,'AppointmentHistory','0..1 : 0..N | '+key) for p,key in [('AppointmentStatus','PreviousStatusID'),('AppointmentStatus','NewStatusID'),('Staff','PreviousStaffID'),('Staff','NewStaffID'),('Service','PreviousServiceID'),('Service','NewServiceID')]],
 'This event table is distinct from temporal versions. Each nullable Previous/New reference has its own enforced FK.')
n('ScreenDefinition','PK ScreenKey','Title; AllowedRoles [JSON]; ActiveFlag')
n('INDICATOR','PK (ScreenKey, FieldKey)','FK ScreenKey','Label; DataType; RequiredFlag','VisibleRoles; EditableRoles; ValueSource','MinimumValue; MaximumValue; PatternRule','EffectiveFrom; EffectiveTo; ActiveFlag')
n('VALUE','PK (ScreenKey, FieldKey, ValueKey)','FK (ScreenKey, FieldKey)','Label; DisplayOrder; ActiveFlag','EffectiveFrom; EffectiveTo')
n('AppointmentInterval','PK AppointmentID [logical source key]','CustomerID; StaffID [logical keys]','StartDateTime; EndDateTime','Derived by appointment triggers','No declared foreign keys')
n('SchemaVersion','PK Version','ScriptName; Checksum','AppliedAt; GitCommit')
page('04 | Dynamic screens and booking integrity',
 ['ScreenDefinition','INDICATOR','VALUE','Appointment','AppointmentInterval','SchemaVersion'],
 [e('ScreenDefinition','INDICATOR','1 : 0..N | ScreenKey'),e('INDICATOR','VALUE','1 : 0..N | ScreenKey + FieldKey'),e('Appointment','AppointmentInterval','1 : 0..1 | AppointmentID','logical')],
 'Interval rows exist for non-cancelled bookings, including no-shows. SchemaVersion has no relational FK links. Role JSON fields are not Role-table FKs.')
version_sources=['Location','UserAccount','Customer','Staff','Service','StaffService','StaffSchedule','AppointmentStatusTransition','Appointment','PaymentTransaction']
source_keys={'StaffSchedule':'ScheduleID','StaffService':'StaffID + ServiceID','AppointmentStatusTransition':'FromStatusID + ToStatusID','UserAccount':'UserID','PaymentTransaction':'TransactionID'}
for source in version_sources:
    key=source_keys.get(source,source+'ID')
    n(source+'Version','PK VersionID','Source key: '+key+' [not FK]','Business-column snapshot','ValidFrom; ValidTo [UTC]','ChangedByUserID [nullable, not FK]','ChangedByLogin; ChangeType','UQ OpenEntity [generated]')
for number,group in [(5,version_sources[:5]),(6,version_sources[5:])]:
    page(f'0{number} | Temporal versions - '+('people and services' if number==5 else 'booking and workflow'),
         [x for s in group for x in [s,s+'Version']],
         [e(s,s+'Version','0..1 : 0..N | source identity','logical') for s in group],
         'Logical lineage, not FKs: deleted records retain versions. One open version per identity; ValidTo closes older versions. vw_TemporalAudit combines versions into attribute-change rows.')
n('DimDate','PK DateKey; UQ FullDate','CalendarYear; CalendarQuarter','MonthNumber; MonthName')
n('DimLocation','PK LocationKey; UQ LocationID','SalonName; City; StateCode; Region','Type 1')
for name,key,attrs in [('DimCustomer','Customer','CustomerName; Phone; ProfileStatus'),('DimStaff','Staff','StaffName; Specialty; ActiveFlag; LocationID'),('DimService','Service','ServiceName; CurrentPrice; DurationMinutes; ActiveFlag')]:
    n(name,'PK '+key+'Key',key+'ID [ODS business key]',attrs,'UQ ('+key+'ID, ValidFrom)','ValidFrom; ValidTo; IsCurrent [Type 2]')
n('DimAppointmentStatus','PK StatusKey; UQ StatusID','StatusName; Type 1')
n('FactAppointment','PK AppointmentFactKey; UQ AppointmentID','Logical keys: DateKey; LocationKey','CustomerKey; StaffKey; ServiceKey; StatusKey','BookedPrice; BookedDurationMinutes','CostAmount = booked-cost snapshot')
n('FactPayment','PK PaymentFactKey; UQ TransactionID','Logical keys: AppointmentID; DateKey','LocationKey; CustomerKey; StaffKey','Amount; TransactionType; PaymentStatus','CostAmount [unused]')
edges=[e(dim,'FactAppointment','0..1 : 0..N | '+key,'logical') for dim,key in [('DimDate','DateKey'),('DimLocation','LocationKey'),('DimCustomer','CustomerKey'),('DimStaff','StaffKey'),('DimService','ServiceKey'),('DimAppointmentStatus','StatusKey')]]
edges += [e(dim,'FactPayment','0..1 : 0..N | '+key,'logical') for dim,key in [('DimDate','DateKey'),('DimLocation','LocationKey'),('DimCustomer','CustomerKey'),('DimStaff','StaffKey'),('FactAppointment','AppointmentID')]]
page('07 | Columnar warehouse star schema',
 ['DimDate','DimLocation','DimCustomer','DimStaff','DimService','DimAppointmentStatus','FactAppointment','FactPayment'],edges,
 'DuckDB declares PK/UQ constraints but no fact-to-dimension FKs. Logical fact keys are nullable. Dimensions/facts also store SourceSystem, LoadedAt and SourceUpdatedAt.')
n('EtlReceipt','MySQL ODS','PK (ConsumerID, SourceObject, VersionID)','DeliveredAt; no declared FKs')
n('WarehouseIdentity','DuckDB warehouse','PK ConsumerID')
n('RawChange','PK (SourceObject, VersionID)','Payload [JSON]')
n('RawStatus','PK StatusID','StatusName; IsFinal')
n('EtlControl','PK EtlControlID; UQ SourceObject','LastTimestamp; LastTieBreakerId','LastRun; Status; RowCount')
n('EtlRun','PK RunID','StartedAt; EndedAt; Status','ExtractedRows; InsertedRows; UpdatedRows','RejectedRows; ErrorText')
n('current_* views','WAREHOUSE VIEWS (not tables)','Latest source versions from RawChange','Location; UserAccount; Customer; Staff','Service; StaffSchedule; Appointment','PaymentTransaction')
page('08 | Intraday load control and lineage',
 ['WarehouseIdentity','EtlReceipt','RawChange','RawStatus','EtlControl','EtlRun','current_* views'],
 [e('WarehouseIdentity','EtlReceipt','1 : 0..N | ConsumerID (cross-database)','logical'),e('RawChange','EtlReceipt','1 : 0..N | SourceObject + VersionID','logical'),e('RawChange','current_* views','latest version / deletion handling','flow'),e('EtlControl','RawChange','tracks progress per source','flow'),e('EtlRun','EtlControl','records load outcome','flow')],
 'Control links are logical, not FKs. Receipt acknowledgements occur after the warehouse commit. RawStatus copies the ODS AppointmentStatus lookup.')
n('AppointmentSummary','REPORT TABLE - no declared PK/FK','Grain: one appointment in ReportWindow','AppointmentID; FullDate; year/quarter; Region','ServiceName; StaffID; StaffName; StatusName','BookedMinutes; NetRevenue; RecognizedCost')
n('ReportWindow','REPORT TABLE - no declared PK/FK','FromDate; ThroughDate; one configured window')
n('QuarterlyRegion','REPORT TABLE - no declared PK/FK','Grain: CalendarYear + CalendarQuarter + Region','Revenue; RecognizedCost; Profit; Appointments')
n('ServiceVolume','REPORT TABLE - no declared PK/FK','Grain: Region + ServiceName','Appointments; CompletedAppointments')
n('OutcomeRates','REPORT TABLE - no declared PK/FK','Grain: Region + CalendarYear + CalendarQuarter','Appointments; Cancelled; NoShows','CancellationRate; NoShowRate')
n('StaffUtilization','REPORT TABLE - no declared PK/FK','Grain: StaffID + StaffName + Region + year/quarter','AvailableMinutes; CompletedMinutes','ReservedMinutes; CompletedUtilizationPercent')
n('RefreshStatus','REPORT TABLE - no declared PK/FK','ReportingRefreshedAt; WarehouseRunID','WarehouseLoadedAt; FromDate; ThroughDate')
n('Warehouse inputs','READ-ONLY warehouse attachment','FactAppointment; FactPayment; dimensions','current_StaffSchedule; current_Staff','current_UserAccount; EtlRun')
page('09 | Reporting database and BI-query lineage',
 ['Warehouse inputs','ReportWindow','AppointmentSummary','QuarterlyRegion','ServiceVolume','OutcomeRates','StaffUtilization','RefreshStatus'],
 [e('Warehouse inputs','AppointmentSummary','join facts + dimensions','flow'),e('ReportWindow','AppointmentSummary','filter appointment dates','flow')]+
 [e('AppointmentSummary',x,'aggregate','flow') for x in ['QuarterlyRegion','ServiceVolume','OutcomeRates','StaffUtilization']]+
 [e('Warehouse inputs','StaffUtilization','schedule capacity + current staff','flow'),e('Warehouse inputs','RefreshStatus','successful warehouse run','flow'),e('ReportWindow','RefreshStatus','report bounds','flow')],
 'Separate DuckDB reporting file. Dotted arrows show data flow, not ER cardinality. Revenue/profit are grouped by appointment quarter and location region; cost counts completed visits.')

writer=PdfWriter()
for alias,pattern in [('HeaderRegular','DejaVu Sans'),('HeaderBold','DejaVu Sans:style=Bold')]:
    font=subprocess.check_output(['fc-match','-f','%{file}',pattern],text=True).strip()
    pdfmetrics.registerFont(TTFont(alias,font))
width,height=landscape(A3)
commit=subprocess.check_output(['git','rev-parse','--short','HEAD'],cwd=ROOT,text=True).strip()
for index,(title,names,edges,note) in enumerate(pages,1):
    dot=['digraph ERD {','graph [rankdir=LR, bgcolor="white", pad="0.25", nodesep="0.45", ranksep="1.0", splines=polyline];',
         'node [shape=plain, fontname="Helvetica", fontsize=12];',
         'edge [fontname="Helvetica", fontsize=10, color="black", arrowsize=0.65];']
    if index in (5,6): dot.append('graph [rankdir=TB];')
    for name in names:
        rows='<TR><TD ALIGN="LEFT"><B>'+escape(name)+'</B></TD></TR>'
        rows+=''.join('<TR><TD ALIGN="LEFT">'+escape(field)+'</TD></TR>' for field in nodes[name])
        dot.append(json.dumps(name)+' [label=<<TABLE BORDER="1" CELLBORDER="0" CELLSPACING="0" CELLPADDING="5" BGCOLOR="white">'+rows+'</TABLE>>];')
    for a,b,label,kind in edges:
        assert a in names and b in names
        style={'fk':'solid','logical':'dashed','flow':'dotted'}[kind]
        dot.append(f'{json.dumps(a)} -> {json.dumps(b)} [label={json.dumps(label)}, style={style}];')
    dot.append('}')
    path=OUT/f'{index:02d}'
    path.with_suffix('.dot').write_text('\n'.join(dot)+'\n')
    for ext in ['pdf','svg']:
        subprocess.run(['dot','-T'+ext,str(path.with_suffix('.dot')),'-o',str(path.with_suffix('.'+ext))],check=True)
    header=io.BytesIO(); c=canvas.Canvas(header,pagesize=(width,height))
    c.setFillColorRGB(1,1,1);c.rect(0,0,width,height,fill=1,stroke=0)
    c.setFillColorRGB(0,0,0);c.setFont('HeaderBold',20);c.drawString(34,height-38,'Hair Fix Salon | Final ERD')
    c.setFont('HeaderRegular',15);c.drawString(34,height-62,title)
    c.setFont('HeaderRegular',10)
    c.drawString(34,height-83,'PK = primary key | UQ = unique | FK = enforced foreign key | Solid = FK | Dashed = logical link | Dotted = data flow')
    c.drawString(34,height-99,'Cardinality labels read parent : child (0..1 optional, 1 exactly one, 0..N zero or many). Selected attributes; see SQL for full columns.')
    # Wrap the footer rather than shrinking it to fit.
    from reportlab.lib.utils import simpleSplit
    for j,line in enumerate(simpleSplit(note,'HeaderRegular',10,width-68)):
        c.drawString(34,50-j*13,line)
    c.setFont('HeaderRegular',9);c.drawString(34,18,f'Robert Martinez-Olivera and Yaswanth Gosukonda | SQL baseline {commit} | December 15, 2026')
    c.drawRightString(width-34,18,f'{index} / {len(pages)}');c.save()
    sheet=PdfReader(header).pages[0];graph=PdfReader(path.with_suffix('.pdf')).pages[0]
    gw,gh=float(graph.mediabox.width),float(graph.mediabox.height)
    scale=min((width-68)/gw,(height-180)/gh)
    x=(width-gw*scale)/2;y=70+(height-180-gh*scale)/2
    sheet.merge_transformed_page(graph,Transformation().scale(scale).translate(x,y))
    writer.add_page(sheet)
writer.add_metadata({'/Title':'Hair Fix Salon - Final ODS, Temporal, Warehouse and Reporting ERD','/Author':'Robert Martinez-Olivera and Yaswanth Gosukonda'})
with PDF.open('wb') as f:writer.write(f)
(ROOT/'docs/erd/model.json').write_text(json.dumps({'sqlBaseline':commit,'nodes':nodes,'pages':pages},indent=2)+'\n')
print(PDF)

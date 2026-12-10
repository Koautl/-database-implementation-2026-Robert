import { refreshReporting } from '../reporting/refresh.js';
try{await refreshReporting();}catch(e){console.error('Reporting refresh failed:',e.code||e.message);process.exitCode=1;}

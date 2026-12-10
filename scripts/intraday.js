import { sweep } from '../warehouse/etl.js';
import { refreshReporting } from '../reporting/refresh.js';
try{await sweep();await refreshReporting();}catch(e){console.error('Intraday pipeline failed:',e.code||e.message);process.exitCode=1;}

import { sweep } from '../warehouse/etl.js';
try{await sweep();}catch(error){console.error('ETL failed:',error.code||error.message);process.exitCode=1;}

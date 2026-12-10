import { readFile } from 'node:fs/promises';
export async function runMysqlFile(connection, path) {
 const source=await readFile(path,'utf8'); let delimiter=';',buffer='';
 for(const line of source.split('\n')){
  if(line.startsWith('DELIMITER ')){delimiter=line.slice(10).trim();continue;}
  if(!buffer && (!line.trim() || line.trim().startsWith('--')))continue;
  buffer+=line+'\n';
  if(buffer.trimEnd().endsWith(delimiter)){await connection.query(buffer.trimEnd().slice(0,-delimiter.length));buffer='';}
 }
 if(buffer.trim())throw new Error('Incomplete SQL statement in '+path);
}

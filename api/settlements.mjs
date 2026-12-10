import {authorize,readBody,reply,failure,HttpError,protectedWrite} from '../lib/database.mjs';
const MONTH=/^\d{4}-(0[1-9]|1[0-2])$/;
const LIST='month,version,rate,status,source_filename,start:snapshot->>start,end:snapshot->>end,groups:snapshot->groups,rate_origin,updated_at,updated_by_email,supply:snapshot->money->>supply,invoice:snapshot->money->>invoice';
export default async function settlements(req,res){
 try{
  const {user}=await authorize(req,req.method==='DELETE'),url=new URL(req.url,'http://localhost'),month=url.searchParams.get('month'),version=url.searchParams.get('version');
  if(req.method==='GET'){
   if(month&&!MONTH.test(month))throw new HttpError(400,'정산 대상월을 확인해 주세요.');
   if(!month){const {data,error}=await user.from('efa_settlements').select(LIST).order('month',{ascending:false}).limit(120);if(error)throw error;return reply(res,200,{records:data});}
   if(url.searchParams.has('history')){
    const {data,error}=await user.from('efa_settlement_versions').select('month,version,rate,status,note,source_filename,start:snapshot->>start,end:snapshot->>end,invoice:snapshot->money->>invoice,created_at,created_by_email').eq('month',month+'-01').order('version',{ascending:false}).limit(100);if(error)throw error;return reply(res,200,{records:data});
   }
   if(version&&!/^\d{1,8}$/.test(version))throw new HttpError(400,'수정 버전을 확인해 주세요.');
   let query=user.from(version?'efa_settlement_versions':'efa_settlements').select('*').eq('month',month+'-01');if(version)query=query.eq('version',Number(version));
   const {data,error}=await query.maybeSingle();if(error)throw error;if(!data)throw new HttpError(404,'저장된 정산이 없습니다.');return reply(res,200,{record:data});
  }
  if(req.method==='DELETE'){
   const body=await readBody(req);
   if(!MONTH.test(body.month||'')||!Number.isInteger(body.version)||body.version<1)throw new HttpError(400,'정산 대상월과 버전을 확인해 주세요.');
   const {data,error}=await user.rpc('efa_delete_settlement_version',{p_month:body.month+'-01',p_version:body.version});
   if(error){const status=({'PT409':409,'PT404':404,'42501':403,'22023':400})[error.code];if(status)throw new HttpError(status,({409:'최신 정산 버전은 삭제할 수 없습니다.',404:'이미 삭제되었거나 없는 버전입니다.',403:'관리자만 수정 이력을 삭제할 수 있습니다.',400:'정산 대상월과 버전을 확인해 주세요.'})[status]);throw error;}
   return reply(res,200,data);
  }
  if(req.method!=='POST'){res.setHeader('Allow','GET, POST, DELETE');return reply(res,405,{error:'지원하지 않는 요청입니다.'});}
  const body=await readBody(req);reply(res,200,await protectedWrite(req,url.searchParams.has('artifact')?'artifact':'save',body));
 }catch(e){failure(res,e);}
}

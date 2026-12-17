"use client";
import { useEffect, useState } from "react";
import { createClient } from "@/lib/supabase/client";

type Invitation={id:string;invite_type:string;invited_email:string|null;expires_at:string;used_at:string|null;revoked_at:string|null;created_at:string};
function token(){const bytes=new Uint8Array(32);crypto.getRandomValues(bytes);return Array.from(bytes,b=>b.toString(16).padStart(2,"0")).join("");}
export default function AdminPanel(){
 const [admin,setAdmin]=useState(false),[loading,setLoading]=useState(true),[rows,setRows]=useState<Invitation[]>([]),[email,setEmail]=useState(""),[days,setDays]=useState("7"),[msg,setMsg]=useState(""),[busy,setBusy]=useState(false);
 const supabase=createClient();
 async function refresh(){setLoading(true);const {data,error}=await supabase.rpc("admin_list_teacher_invitations");if(error){setAdmin(false);setMsg(error.message);}else{setAdmin(true);setRows(data??[]);}setLoading(false);}
 useEffect(()=>{void refresh();},[]);
 async function bootstrap(){setBusy(true);setMsg("");const {error}=await supabase.rpc("bootstrap_first_admin");setMsg(error?error.message:"首位超级管理员初始化成功。请刷新页面。");setBusy(false);if(!error)await refresh();}
 async function create(kind:"link"|"code"){setBusy(true);setMsg("");const raw=token();const {error}=await supabase.rpc("admin_create_teacher_invitation",{p_token:raw,p_invite_type:kind,p_invited_email:email||null,p_valid_days:Number(days)});if(error){setMsg(error.message);}else{const origin=location.origin;const value=kind==="link"?`${origin}/invite?token=${raw}`:raw;try{await navigator.clipboard.writeText(value);setMsg(`${kind==="link"?"邀请链接":"邀请码"}已创建并复制。请妥善保存，原始凭证只显示这一次：${value}`);}catch{setMsg(`已创建，请复制并保存：${value}`);}await refresh();}setBusy(false);}
 async function revoke(id:string){const {error}=await supabase.rpc("admin_revoke_teacher_invitation",{p_id:id});setMsg(error?.message??"邀请已撤销");await refresh();}
 if(loading)return <section className="card">正在检查管理员权限…</section>;
 if(!admin)return <section className="card"><h2>平台管理员初始化</h2><p className="muted">使用已验证的预设管理员邮箱登录后，可以初始化首位超级管理员。此操作只能成功一次。</p><button className="btn" disabled={busy} onClick={bootstrap}>初始化首位超级管理员</button>{msg&&<p>{msg}</p>}</section>;
 return <section className="card" style={{marginTop:16}}><div style={{display:"flex",justifyContent:"space-between",gap:12,flexWrap:"wrap"}}><div><h2 style={{margin:"0 0 5px"}}>平台管理员 · 教师邀请</h2><p className="muted" style={{margin:0,fontSize:13}}>创建专属邀请链接或一次性邀请码。</p></div><button className="btn" onClick={refresh}>刷新记录</button></div>
 <div style={{display:"grid",gridTemplateColumns:"repeat(auto-fit,minmax(190px,1fr))",gap:10,marginTop:18}}><label className="field">指定教师邮箱（可选）<input className="input" type="email" value={email} onChange={e=>setEmail(e.target.value)} placeholder="teacher@example.com"/></label><label className="field">有效期<select className="input" value={days} onChange={e=>setDays(e.target.value)}><option value="1">1 天</option><option value="3">3 天</option><option value="7">7 天</option><option value="14">14 天</option><option value="30">30 天</option></select></label></div>
 <div style={{display:"flex",gap:9,flexWrap:"wrap",marginTop:12}}><button className="btn" disabled={busy} onClick={()=>create("link")}>生成邀请链接</button><button className="btn" disabled={busy} onClick={()=>create("code")}>生成邀请码</button></div>
 {msg&&<p style={{fontSize:13,background:"#eff6ff",padding:12,borderRadius:9,overflowWrap:"anywhere"}}>{msg}</p>}
 <h3 style={{marginTop:24}}>最近邀请记录</h3><div style={{overflowX:"auto"}}><table style={{width:"100%",borderCollapse:"collapse",fontSize:13}}><thead><tr><th align="left">类型</th><th align="left">指定邮箱</th><th align="left">状态</th><th align="left">到期时间</th><th></th></tr></thead><tbody>{rows.map(r=><tr key={r.id} style={{borderTop:"1px solid #e7edf4"}}><td>{r.invite_type==="link"?"邀请链接":"邀请码"}</td><td>{r.invited_email??"不限"}</td><td>{r.used_at?"已使用":r.revoked_at?"已撤销":new Date(r.expires_at)<new Date()?"已过期":"未使用"}</td><td>{new Date(r.expires_at).toLocaleString()}</td><td>{!r.used_at&&!r.revoked_at&&new Date(r.expires_at)>new Date()&&<button className="btn" onClick={()=>revoke(r.id)}>撤销</button>}</td></tr>)}</tbody></table></div></section>;
}

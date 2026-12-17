"use client";
import { useState } from "react";
import { createClient } from "@/lib/supabase/client";
import AdminPanel from "@/components/AdminPanel";

type Role="teacher"|"student"|"parent"|"pending";
export default function Dashboard({email,displayName,role}:{email:string;displayName:string;role:Role|string}) {
  const [code,setCode]=useState(""); const [msg,setMsg]=useState(""); const [busy,setBusy]=useState(false);
  const [inviteToken,setInviteToken]=useState(""); const [inviteMsg,setInviteMsg]=useState("");
  async function bindChild(e:React.FormEvent){
    e.preventDefault();setBusy(true);setMsg("");
    try{
      const {data,error}=await createClient().rpc("redeem_parent_code",{p_code:code.trim().toUpperCase()});
      if(error)throw error;
      setMsg(data?.message??"绑定申请已处理。");
    }catch(err){setMsg(err instanceof Error?err.message:"绑定失败");}
    finally{setBusy(false);}
  }
  async function redeemInvite(e:React.FormEvent){e.preventDefault();setBusy(true);setInviteMsg("");const {error}=await createClient().rpc("redeem_teacher_invitation",{p_token:inviteToken.trim(),p_display_name:displayName});setInviteMsg(error?error.message:"教师邀请兑换成功，请刷新页面。");setBusy(false);}
  async function logout(){await createClient().auth.signOut();location.reload();}
  return <main style={{maxWidth:1000,margin:"35px auto",padding:18}}>
    <header className="card" style={{display:"flex",justifyContent:"space-between",alignItems:"center",gap:12,flexWrap:"wrap"}}>
      <div><div style={{fontSize:22,fontWeight:800}}>✦ 班级星球</div><div className="muted" style={{fontSize:12}}>ClassSpace 云端班级管理</div></div>
      <div style={{fontSize:13}}>{displayName} · {email} <button className="btn" style={{marginLeft:10}} onClick={logout}>退出</button></div>
    </header>
    <section style={{marginTop:18}} className="card">
      <div className="muted" style={{fontSize:12}}>当前账号身份</div>
      <h2 style={{margin:"7px 0 5px",fontSize:23}}>{role==="teacher"?"教师端":role==="student"?"学生端":role==="parent"?"家长端":"待管理员授权"}</h2>
      <p className="muted" style={{fontSize:13,lineHeight:1.7}}>
        {role==="teacher"?"教师账号可管理已授权班级、学生、积分、考勤和家长绑定。":role==="student"?"学生账号可查看本人档案、积分和任务。":role==="parent"?"家长账号只能查看已由教师授权绑定的孩子。":"账号已登录，但尚未分配角色。请联系班级管理员完成身份授权。"}
      </p>
    </section>
    {role==="parent"&&<section className="card" style={{marginTop:16}}>
      <h3 style={{marginTop:0}}>绑定孩子</h3><p className="muted" style={{fontSize:13}}>请输入班主任提供的一次性绑定码。绑定成功后，家长才能查看孩子的班级资料。</p>
      <form onSubmit={bindChild} style={{display:"flex",gap:9,flexWrap:"wrap"}}>
        <input className="input" style={{maxWidth:300}} value={code} onChange={e=>setCode(e.target.value)} placeholder="例如：AB12CD34" required />
        <button className="btn" disabled={busy}>{busy?"提交中…":"绑定孩子"}</button>
      </form>{msg&&<p style={{fontSize:13,marginTop:10}}>{msg}</p>}
    </section>}
    {role==="pending"&&<section className="card" style={{marginTop:16}}><h3>兑换教师邀请</h3><p className="muted" style={{fontSize:13}}>如果你通过邮箱验证完成注册，请登录后在这里输入管理员发给你的邀请码或链接凭证。</p><form onSubmit={redeemInvite} style={{display:"flex",gap:9,flexWrap:"wrap"}}><input className="input" style={{maxWidth:360}} value={inviteToken} onChange={e=>setInviteToken(e.target.value)} placeholder="粘贴邀请码或链接中的凭证" required/><button className="btn" disabled={busy}>验证并激活教师身份</button></form>{inviteMsg&&<p style={{fontSize:13}}>{inviteMsg}</p>}</section>}
    <AdminPanel/>
    {role==="teacher"&&<section className="card" style={{marginTop:16}}>
      <h3 style={{marginTop:0}}>教师工作台已连接</h3>
      <p className="muted" style={{fontSize:13}}>数据库基础结构已包含班级、成员、学生档案、积分流水、考勤、任务和家长绑定。下一步可扩展完整管理页面与班级邀请流程。</p>
    </section>}
    {role==="student"&&<section className="card" style={{marginTop:16}}><h3 style={{marginTop:0}}>我的成长空间</h3><p className="muted" style={{fontSize:13}}>学生数据仅向本人和获得授权的教师、家长开放。</p></section>}
    {role==="pending"&&<section className="card" style={{marginTop:16}}><p style={{fontSize:13}}>为防止用户自行冒充教师或家长，角色不能由注册表单自行选择。请管理员在 Supabase 中审核并分配身份。</p></section>}
  </main>;
}

"use client";
import { useState } from "react";
import { createClient } from "@/lib/supabase/client";

export default function AuthPanel({ configured }: { configured: boolean }) {
  const [email,setEmail]=useState(""); const [password,setPassword]=useState("");
 const [message,setMessage]=useState(""); const [busy,setBusy]=useState(false);
  async function submit(e:React.FormEvent){
    e.preventDefault(); setMessage(""); setBusy(true);
    try {
      const supabase=createClient();
      if(true){
        const {error}=await supabase.auth.signInWithPassword({email,password});
        if(error) throw error;
        location.reload();
      }
    } catch(err) { setMessage(err instanceof Error?err.message:"操作失败，请稍后重试。"); }
    finally { setBusy(false); }
  }
  return <main style={{maxWidth:440,margin:"8vh auto",padding:20}}>
    <div className="card">
      <div style={{display:"flex",gap:12,alignItems:"center",marginBottom:24}}>
        <div style={{background:"#2866dc",color:"white",borderRadius:13,padding:12,fontSize:22}}>✦</div>
        <div><h1 style={{fontSize:23,fontWeight:800,margin:0}}>班级星球</h1><div className="muted" style={{fontSize:12}}>ClassSpace · 智慧班级管理</div></div>
      </div>
      {!configured ? <div style={{background:"#fff7e8",padding:14,borderRadius:10,fontSize:14}}>尚未连接云端项目。请先复制 <code>.env.example</code> 为 <code>.env.local</code>，填写 Supabase 项目 URL 和公钥，然后运行数据库迁移。</div> :
      <form onSubmit={submit} style={{display:"grid",gap:13}}>
        <label style={{fontSize:13}}>邮箱<input className="input" type="email" required value={email} onChange={e=>setEmail(e.target.value)} /></label>
        <label style={{fontSize:13}}>密码<input className="input" type="password" minLength={8} required value={password} onChange={e=>setPassword(e.target.value)} /></label>
        <button className="btn" disabled={busy}>{busy?"处理中…":"登录班级星球"}</button>
        {message&&<p style={{fontSize:13,background:"#eff6ff",padding:11,borderRadius:9}}>{message}</p>}
      </form>}
      <p className="muted" style={{fontSize:11,lineHeight:1.7,marginTop:22}}>平台采用管理员邀请制。教师请使用管理员发放的专属邀请链接注册；普通用户不能自行创建教师账号。</p>
    </div>
  </main>;
}

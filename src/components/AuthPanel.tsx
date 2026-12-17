"use client";
import { useState } from "react";
import { createClient } from "@/lib/supabase/client";

export default function AuthPanel({ configured }: { configured: boolean }) {
  const [mode,setMode]=useState<"login"|"signup">("login");
  const [email,setEmail]=useState(""); const [password,setPassword]=useState("");
  const [name,setName]=useState(""); const [message,setMessage]=useState(""); const [busy,setBusy]=useState(false);
  async function submit(e:React.FormEvent){
    e.preventDefault(); setMessage(""); setBusy(true);
    try {
      const supabase=createClient();
      if(mode==="login"){
        const {error}=await supabase.auth.signInWithPassword({email,password});
        if(error) throw error;
        location.reload();
      } else {
        const {error}=await supabase.auth.signUp({email,password,options:{data:{display_name:name}}});
        if(error) throw error;
        setMessage("注册申请已提交。请检查邮箱确认邮件；账号角色需要由班级管理员分配。");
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
        <div style={{display:"flex",gap:8}}>
          <button type="button" className="btn" style={{background:mode==="login"?"#2866dc":"#edf2f8",color:mode==="login"?"white":"#52647c"}} onClick={()=>setMode("login")}>登录</button>
          <button type="button" className="btn" style={{background:mode==="signup"?"#2866dc":"#edf2f8",color:mode==="signup"?"white":"#52647c"}} onClick={()=>setMode("signup")}>注册</button>
        </div>
        {mode==="signup"&&<label style={{fontSize:13}}>姓名<input className="input" required value={name} onChange={e=>setName(e.target.value)} /></label>}
        <label style={{fontSize:13}}>邮箱<input className="input" type="email" required value={email} onChange={e=>setEmail(e.target.value)} /></label>
        <label style={{fontSize:13}}>密码<input className="input" type="password" minLength={8} required value={password} onChange={e=>setPassword(e.target.value)} /></label>
        <button className="btn" disabled={busy}>{busy?"处理中…":mode==="login"?"登录班级星球":"创建账号"}</button>
        {message&&<p style={{fontSize:13,background:"#eff6ff",padding:11,borderRadius:9}}>{message}</p>}
      </form>}
      <p className="muted" style={{fontSize:11,lineHeight:1.7,marginTop:22}}>安全提示：注册不会自行授予教师或家长权限。正式角色需通过管理员授权或有效邀请完成。</p>
    </div>
  </main>;
}

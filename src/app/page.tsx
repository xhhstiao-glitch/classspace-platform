import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import AuthPanel from "@/components/AuthPanel";
import Dashboard from "@/components/Dashboard";

export default async function Home() {
  let supabase;
  try { supabase = await createClient(); } catch { return <AuthPanel configured={false} />; }
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return <AuthPanel configured />;
  const { data: profile } = await supabase.from("profiles").select("display_name, role").eq("id", user.id).maybeSingle();
  return <Dashboard email={user.email ?? ""} displayName={profile?.display_name ?? "新用户"} role={profile?.role ?? "pending"} />;
}

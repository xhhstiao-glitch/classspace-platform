-- ClassSpace Phase 1: invitation-only teacher onboarding + first platform administrator.
-- Run once after 001_initial_schema.sql in Supabase SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.platform_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  granted_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.teacher_invitations (
  id uuid primary key default gen_random_uuid(),
  token_hash text not null unique,
  invite_type text not null check (invite_type in ('link','code')),
  invited_email text,
  created_by uuid not null references auth.users(id),
  expires_at timestamptz not null,
  max_uses integer not null default 1 check (max_uses = 1),
  used_at timestamptz,
  used_by uuid references auth.users(id),
  revoked_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists teacher_invitations_created_at_idx on public.teacher_invitations(created_at desc);

create table if not exists public.invitation_events (
  id uuid primary key default gen_random_uuid(),
  invitation_id uuid references public.teacher_invitations(id) on delete set null,
  actor_id uuid references auth.users(id) on delete set null,
  event_type text not null check (event_type in ('created','redeemed','revoked','expired')),
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.platform_admins enable row level security;
alter table public.teacher_invitations enable row level security;
alter table public.invitation_events enable row level security;

create or replace function public.is_platform_admin()
returns boolean language sql stable security definer set search_path=public,auth
as $$ select exists(select 1 from public.platform_admins a where a.user_id=auth.uid()); $$;

-- One-time bootstrap: only the preconfigured, email-confirmed account can claim
-- the initial admin seat, and only while no platform admin exists.
create or replace function public.bootstrap_first_admin()
returns boolean language plpgsql security definer set search_path=public,auth
as $$
declare current_email text;
begin
 if auth.uid() is null then raise exception '请先登录'; end if;
 select lower(email) into current_email from auth.users where id=auth.uid() and email_confirmed_at is not null;
 if current_email is distinct from 'hexiaoheng@hunnu.edu.cn' then raise exception '当前账号不是预设管理员邮箱或邮箱尚未验证'; end if;
 if exists(select 1 from public.platform_admins) then raise exception '首位管理员已初始化'; end if;
 insert into public.platform_admins(user_id) values(auth.uid());
 insert into public.profiles(id,display_name,role) values(auth.uid(),'平台超级管理员',null)
 on conflict(id) do update set display_name=case when profiles.display_name='' then '平台超级管理员' else profiles.display_name end;
 return true;
end; $$;

create or replace function public.admin_create_teacher_invitation(
  p_token text, p_invite_type text, p_invited_email text default null, p_valid_days integer default 7
) returns uuid language plpgsql security definer set search_path=public,auth
as $$
declare new_id uuid;
begin
 if not public.is_platform_admin() then raise exception '无权创建教师邀请'; end if;
 if length(p_token)<32 then raise exception '邀请凭证长度不足'; end if;
 if p_invite_type not in ('link','code') then raise exception '邀请类型无效'; end if;
 if p_valid_days not between 1 and 30 then raise exception '有效期必须为 1 至 30 天'; end if;
 insert into public.teacher_invitations(token_hash,invite_type,invited_email,created_by,expires_at)
 values(encode(digest(p_token,'sha256'),'hex'),p_invite_type,nullif(lower(trim(p_invited_email)),''),auth.uid(),now()+make_interval(days=>p_valid_days))
 returning id into new_id;
 insert into public.invitation_events(invitation_id,actor_id,event_type) values(new_id,auth.uid(),'created');
 return new_id;
end; $$;

create or replace function public.admin_list_teacher_invitations()
returns table(id uuid,invite_type text,invited_email text,expires_at timestamptz,used_at timestamptz,used_by uuid,revoked_at timestamptz,created_at timestamptz)
language plpgsql stable security definer set search_path=public,auth
as $$
begin
 if not public.is_platform_admin() then raise exception '无权查看邀请记录'; end if;
 return query select i.id,i.invite_type,i.invited_email,i.expires_at,i.used_at,i.used_by,i.revoked_at,i.created_at from public.teacher_invitations i order by i.created_at desc limit 200;
end; $$;

create or replace function public.admin_revoke_teacher_invitation(p_id uuid)
returns boolean language plpgsql security definer set search_path=public,auth
as $$
begin
 if not public.is_platform_admin() then raise exception '无权撤销邀请'; end if;
 update public.teacher_invitations set revoked_at=now() where id=p_id and used_at is null and revoked_at is null;
 if not found then raise exception '邀请不存在、已使用或已撤销'; end if;
 insert into public.invitation_events(invitation_id,actor_id,event_type) values(p_id,auth.uid(),'revoked');
 return true;
end; $$;

-- Called after a user signs up with a valid invitation token. The raw token is
-- never stored; the invite is one-use and bound to the authenticated email.
create or replace function public.redeem_teacher_invitation(p_token text, p_display_name text)
returns boolean language plpgsql security definer set search_path=public,auth
as $$
declare inv public.teacher_invitations%rowtype; current_email text;
begin
 if auth.uid() is null then raise exception '请先登录'; end if;
 select lower(email) into current_email from auth.users where id=auth.uid() and email_confirmed_at is not null;
 if current_email is null then raise exception '请先完成邮箱验证，再兑换教师邀请'; end if;
 select * into inv from public.teacher_invitations
 where token_hash=encode(digest(trim(p_token),'sha256'),'hex')
 and used_at is null and revoked_at is null and expires_at>now()
 for update;
 if not found then raise exception '邀请无效、已使用、已撤销或已过期'; end if;
 if inv.invited_email is not null and inv.invited_email<>current_email then raise exception '此邀请仅限指定邮箱使用'; end if;
 update public.teacher_invitations set used_at=now(),used_by=auth.uid() where id=inv.id;
 update public.profiles set display_name=coalesce(nullif(trim(p_display_name),''),display_name),role='teacher' where id=auth.uid();
 if not found then raise exception '用户资料尚未创建，请重新登录后重试'; end if;
 insert into public.invitation_events(invitation_id,actor_id,event_type) values(inv.id,auth.uid(),'redeemed');
 return true;
end; $$;

-- Admin can see all teachers; users cannot read the admin or invite tables directly.
create policy "platform admins manage admin roster" on public.platform_admins for select using (public.is_platform_admin());
create policy "platform admins read invitations" on public.teacher_invitations for select using (public.is_platform_admin());
create policy "platform admins read invitation events" on public.invitation_events for select using (public.is_platform_admin());

revoke all on function public.bootstrap_first_admin() from public;
revoke all on function public.admin_create_teacher_invitation(text,text,text,integer) from public;
revoke all on function public.admin_list_teacher_invitations() from public;
revoke all on function public.admin_revoke_teacher_invitation(uuid) from public;
revoke all on function public.redeem_teacher_invitation(text,text) from public;
grant execute on function public.bootstrap_first_admin() to authenticated;
grant execute on function public.admin_create_teacher_invitation(text,text,text,integer) to authenticated;
grant execute on function public.admin_list_teacher_invitations() to authenticated;
grant execute on function public.admin_revoke_teacher_invitation(uuid) to authenticated;
grant execute on function public.redeem_teacher_invitation(text,text) to authenticated;

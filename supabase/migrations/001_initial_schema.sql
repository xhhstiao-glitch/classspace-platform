-- ClassSpace initial schema. Run in Supabase SQL Editor as project owner.
create extension if not exists pgcrypto;

create type public.member_role as enum ('teacher','student','parent');
create type public.attendance_status as enum ('present','late','leave','absent');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  role public.member_role,
  created_at timestamptz not null default now()
);

create table public.classrooms (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  school_name text,
  owner_id uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.class_memberships (
  id uuid primary key default gen_random_uuid(),
  classroom_id uuid not null references public.classrooms(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role public.member_role not null,
  created_at timestamptz not null default now(),
  unique(classroom_id,user_id)
);

create table public.students (
  id uuid primary key default gen_random_uuid(),
  classroom_id uuid not null references public.classrooms(id) on delete cascade,
  user_id uuid unique references public.profiles(id) on delete set null,
  full_name text not null,
  student_number text,
  group_name text,
  created_at timestamptz not null default now()
);

create table public.parent_links (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  parent_user_id uuid not null references public.profiles(id) on delete cascade,
  approved_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  unique(student_id,parent_user_id)
);

create table public.parent_binding_codes (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  code_hash text not null unique,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.point_transactions (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  classroom_id uuid not null references public.classrooms(id) on delete cascade,
  created_by uuid not null references public.profiles(id),
  points integer not null check(points between -100 and 100),
  reason text not null,
  created_at timestamptz not null default now()
);

create table public.attendance_records (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  classroom_id uuid not null references public.classrooms(id) on delete cascade,
  attendance_date date not null default current_date,
  status public.attendance_status not null,
  note text,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  unique(student_id,attendance_date)
);

create table public.class_tasks (
  id uuid primary key default gen_random_uuid(),
  classroom_id uuid not null references public.classrooms(id) on delete cascade,
  title text not null,
  description text,
  reward_points integer not null default 0 check(reward_points between 0 and 100),
  due_at timestamptz,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.task_completions (
  id uuid primary key default gen_random_uuid(),
  task_id uuid not null references public.class_tasks(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  completed_at timestamptz not null default now(),
  unique(task_id,student_id)
);

create index on public.class_memberships(user_id);
create index on public.students(classroom_id);
create index on public.parent_links(parent_user_id);
create index on public.point_transactions(student_id,created_at desc);
create index on public.attendance_records(classroom_id,attendance_date desc);

-- Create a profile on signup. Role remains NULL until trusted admin/invite flow assigns it.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path=public
as $$
begin
  insert into public.profiles(id,display_name)
  values(new.id,coalesce(new.raw_user_meta_data->>'display_name',''));
  return new;
end; $$;
create trigger on_auth_user_created after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.is_class_teacher(p_classroom uuid)
returns boolean language sql stable security definer set search_path=public
as $$
 select exists(select 1 from public.class_memberships m
 where m.classroom_id=p_classroom and m.user_id=auth.uid() and m.role='teacher');
$$;

create or replace function public.can_view_student(p_student uuid)
returns boolean language sql stable security definer set search_path=public
as $$
 select exists(
  select 1 from public.students s
  where s.id=p_student and (
   s.user_id=auth.uid()
   or exists(select 1 from public.class_memberships m where m.classroom_id=s.classroom_id and m.user_id=auth.uid() and m.role='teacher')
   or exists(select 1 from public.parent_links l where l.student_id=s.id and l.parent_user_id=auth.uid())
  )
 );
$$;

alter table public.profiles enable row level security;
alter table public.classrooms enable row level security;
alter table public.class_memberships enable row level security;
alter table public.students enable row level security;
alter table public.parent_links enable row level security;
alter table public.parent_binding_codes enable row level security;
alter table public.point_transactions enable row level security;
alter table public.attendance_records enable row level security;
alter table public.class_tasks enable row level security;
alter table public.task_completions enable row level security;

create policy "profile self only" on public.profiles for select using (id=auth.uid());
create policy "update own profile name" on public.profiles for update using(id=auth.uid()) with check(id=auth.uid());

create policy "class members can view classroom" on public.classrooms for select
using(owner_id=auth.uid() or exists(select 1 from public.class_memberships m where m.classroom_id=id and m.user_id=auth.uid()));
create policy "teacher creates classroom" on public.classrooms for insert with check(owner_id=auth.uid());
create policy "owner updates classroom" on public.classrooms for update using(owner_id=auth.uid()) with check(owner_id=auth.uid());

create policy "members see own membership" on public.class_memberships for select
using(user_id=auth.uid() or public.is_class_teacher(classroom_id));
create policy "owner adds class memberships" on public.class_memberships for insert
with check(exists(select 1 from public.classrooms c where c.id=classroom_id and c.owner_id=auth.uid()));

create policy "authorized student visibility" on public.students for select using(public.can_view_student(id));
create policy "teacher manages student records" on public.students for all
using(public.is_class_teacher(classroom_id)) with check(public.is_class_teacher(classroom_id));

create policy "parent and teacher view links" on public.parent_links for select
using(parent_user_id=auth.uid() or public.is_class_teacher((select classroom_id from public.students where id=student_id)));
create policy "teacher approves parent link" on public.parent_links for insert
with check(approved_by=auth.uid() and public.is_class_teacher((select classroom_id from public.students where id=student_id)));

create policy "teacher manages binding codes" on public.parent_binding_codes for all
using(public.is_class_teacher((select classroom_id from public.students where id=student_id)))
with check(created_by=auth.uid() and public.is_class_teacher((select classroom_id from public.students where id=student_id)));

create policy "authorized point history" on public.point_transactions for select using(public.can_view_student(student_id));
create policy "teacher creates point history" on public.point_transactions for insert
with check(created_by=auth.uid() and public.is_class_teacher(classroom_id) and exists(select 1 from public.students s where s.id=student_id and s.classroom_id=point_transactions.classroom_id));

create policy "authorized attendance view" on public.attendance_records for select using(public.can_view_student(student_id));
create policy "teacher manages attendance" on public.attendance_records for all
using(public.is_class_teacher(classroom_id)) with check(public.is_class_teacher(classroom_id));

create policy "class members view tasks" on public.class_tasks for select
using(exists(select 1 from public.class_memberships m where m.classroom_id=classroom_id and m.user_id=auth.uid()));
create policy "teacher manages tasks" on public.class_tasks for all
using(public.is_class_teacher(classroom_id)) with check(public.is_class_teacher(classroom_id));

create policy "authorized completion view" on public.task_completions for select using(public.can_view_student(student_id));
create policy "student or teacher records completion" on public.task_completions for insert
with check(
  exists(select 1 from public.students s where s.id=student_id and s.user_id=auth.uid())
  or exists(select 1 from public.students s where s.id=student_id and public.is_class_teacher(s.classroom_id))
);

-- Teacher generates a one-time code; raw code is returned only once, only its hash is stored.
create or replace function public.create_parent_binding_code(p_student uuid)
returns text language plpgsql security definer set search_path=public
as $$
declare raw_code text; classroom uuid;
begin
 select classroom_id into classroom from public.students where id=p_student;
 if classroom is null or not public.is_class_teacher(classroom) then raise exception '无权为该学生生成绑定码'; end if;
 raw_code := upper(substr(encode(gen_random_bytes(8),'hex'),1,8));
 insert into public.parent_binding_codes(student_id,code_hash,expires_at,created_by)
 values(p_student,encode(digest(raw_code,'sha256'),'hex'),now()+interval '48 hours',auth.uid());
 return raw_code;
end; $$;

-- Parent redeems code. Binding is created only if the authenticated account is a parent.
create or replace function public.redeem_parent_code(p_code text)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare rec public.parent_binding_codes%rowtype; profile_role public.member_role;
begin
 select role into profile_role from public.profiles where id=auth.uid();
 if profile_role is distinct from 'parent' then raise exception '当前账号不是已授权的家长账号'; end if;
 select * into rec from public.parent_binding_codes
 where code_hash=encode(digest(upper(trim(p_code)),'sha256'),'hex')
 and used_at is null and expires_at>now() for update;
 if not found then raise exception '绑定码无效、已使用或已过期'; end if;
 insert into public.parent_links(student_id,parent_user_id,approved_by)
 values(rec.student_id,auth.uid(),rec.created_by)
 on conflict(student_id,parent_user_id) do nothing;
 update public.parent_binding_codes set used_at=now() where id=rec.id;
 return jsonb_build_object('success',true,'message','绑定成功。现在可以查看已绑定孩子的授权信息。');
end; $$;

revoke all on function public.create_parent_binding_code(uuid) from public;
grant execute on function public.create_parent_binding_code(uuid) to authenticated;
revoke all on function public.redeem_parent_code(text) from public;
grant execute on function public.redeem_parent_code(text) to authenticated;

-- Important: assign trusted roles through the Supabase dashboard/admin workflow,
-- never from client-provided signup metadata.

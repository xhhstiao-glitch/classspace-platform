-- ClassSpace Phase 2: teacher workspace access and indexes.
-- Run once after 002_invitation_admin.sql.

-- A classroom owner is always its teacher, even before a membership row exists.
create or replace function public.is_class_teacher(p_classroom uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.classrooms c
    where c.id = p_classroom and c.owner_id = auth.uid()
  ) or exists (
    select 1 from public.class_memberships m
    where m.classroom_id = p_classroom
      and m.user_id = auth.uid()
      and m.role = 'teacher'
  );
$$;

-- Backfill owner memberships for classrooms that already exist.
insert into public.class_memberships (classroom_id, user_id, role)
select c.id, c.owner_id, 'teacher'::public.member_role
from public.classrooms c
where not exists (
  select 1 from public.class_memberships m
  where m.classroom_id = c.id and m.user_id = c.owner_id
)
on conflict (classroom_id, user_id) do nothing;

-- Prevent a classroom owner from assigning arbitrary student/parent roles through
-- the membership table. Student and parent onboarding will use dedicated flows.
drop policy if exists "owner adds class memberships" on public.class_memberships;
create policy "owner adds teacher memberships" on public.class_memberships
for insert to authenticated
with check (
  role = 'teacher'
  and exists (
    select 1 from public.classrooms c
    where c.id = classroom_id and c.owner_id = auth.uid()
  )
);

create index if not exists students_classroom_name_idx
  on public.students (classroom_id, full_name);
create index if not exists attendance_classroom_date_student_idx
  on public.attendance_records (classroom_id, attendance_date desc, student_id);
create index if not exists points_classroom_created_idx
  on public.point_transactions (classroom_id, created_at desc);

comment on function public.is_class_teacher(uuid) is
  'Returns true for the classroom owner or an explicitly assigned teacher member.';

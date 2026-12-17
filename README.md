# 班级星球 ClassSpace — 云端平台起步项目

这是一个 Next.js + Supabase 起步工程，包含邮箱密码认证、用户资料、角色授权基础、班级/学生/积分/考勤/任务数据表，以及一次性家长绑定码 RPC。

## 重要说明

此项目是可部署的开发起点，不是已经替你创建云端项目的在线服务。需要你自己的 Supabase 项目和部署账号。当前代码没有服务端管理员密钥，也不会在客户端暴露 service-role key。

## 1. 创建 Supabase 项目

1. 在 https://supabase.com 创建项目。
2. 打开 SQL Editor，运行 `supabase/migrations/001_initial_schema.sql`。
3. 在 Project Settings → API 中复制 Project URL 和 anon/publishable key。
4. 将 `.env.example` 复制为 `.env.local`，填入环境变量。

## 2. 本地运行

需要 Node.js 20.9 或更高版本。

```bash
npm install
npm run dev
```

打开 http://localhost:3000 。

## 3. 身份与授权流程

- 用户通过邮箱注册，系统创建 profile，但 role 默认为 NULL。
- 不允许用户在注册页面自行选择 teacher / parent / student，避免冒充教师。
- 项目管理员审核身份后，通过可信管理流程设置 `profiles.role` 并创建班级成员关系。
- 教师创建学生档案，并为学生生成一次性家长绑定码。
- 家长注册并经管理员设置为 parent 后，输入绑定码；数据库函数验证有效期、一次性使用状态和家长身份，再建立 parent_links。
- 学生账号需由管理员/教师通过受控流程关联到 students.user_id。

## 4.1 邀请制与首位平台管理员（第一阶段）

1. 在 Supabase SQL Editor 中，先运行原有 `001_initial_schema.sql`（如果已执行，不要重复执行）。
2. 再运行新增的 `002_invitation_admin.sql`。
3. Supabase Auth 中启用邮箱确认，并配置正式 SMTP；教师必须先确认邮箱。
4. 使用 `hexiaoheng@hunnu.edu.cn` 注册并确认邮箱，然后登录 ClassSpace。
5. 在登录后的页面选择“初始化首位超级管理员”。该邮箱写在迁移函数中，且只有平台尚无管理员时才能初始化一次。
6. 初始化成功后，在“平台管理员 · 教师邀请”中生成邀请链接或邀请码。原始凭证只在创建时显示/复制一次，请安全保存。
7. 教师通过 `/invite?token=...` 注册；若 Supabase 邮箱确认导致注册后没有登录会话，教师确认邮箱并登录后，在待授权页面粘贴邀请凭证完成兑换。

邀请默认一次性使用，默认有效期 7 天（管理员可选 1/3/7/14/30 天），可选绑定指定邮箱。数据库仅保存 SHA-256 哈希。普通用户不能自行创建教师身份。

**重要：** `002_invitation_admin.sql` 只能在原始迁移已成功执行后运行一次。首位管理员邮箱目前固定为 `hexiaoheng@hunnu.edu.cn`；若将来更换，必须由项目维护者审查并修改迁移函数，不能开放给客户端自行指定管理员邮箱。

## 4. 角色授权示例（仅由项目管理员在 SQL Editor 执行）

先从 Authentication → Users 取得用户 UUID，再执行相应语句：

```sql
-- 将某个已审核账号设为教师
update public.profiles set role='teacher' where id='USER_UUID';

-- 创建班级
insert into public.classrooms(name, school_name, owner_id)
values ('三年级一班', '示例学校', 'TEACHER_UUID')
returning id;

-- 把教师加入班级（classroom_id 使用上一步返回值）
insert into public.class_memberships(classroom_id,user_id,role)
values ('CLASS_UUID','TEACHER_UUID','teacher');

-- 将已审核家长设为家长
update public.profiles set role='parent' where id='PARENT_UUID';

-- 将已审核学生账号设为学生，并关联学生档案
update public.profiles set role='student' where id='STUDENT_UUID';
update public.students set user_id='STUDENT_UUID' where id='STUDENT_RECORD_UUID';
```

## 5. 家长绑定码（教师登录后调用）

```ts
const { data, error } = await supabase.rpc("create_parent_binding_code", {
  p_student: "STUDENT_RECORD_UUID"
});
// data 是只显示一次的 8 位绑定码；请安全地交给该学生家长。
```

家长端已接入 `redeem_parent_code` RPC。绑定码 48 小时过期、成功兑换后不可重复使用。

## 6. 上线前必须完成

- 完成教师班级管理 UI、管理员账号停用/恢复、完整组织成员管理。
- 配置邮箱 SMTP、邮件确认、密码重置和登录限流。
- 增加审计日志、数据备份、删除/导出流程。
- 复核 RLS 策略，特别是班级成员邀请、学生账号关联和任务完成奖励的业务规则。
- 不要把 service-role key 放进 `NEXT_PUBLIC_*` 或浏览器代码。
- 生产环境建议增加家长绑定审批/撤销、学生转班、监护人多子女绑定和账号恢复。
- 根据学校所在地法律和校方要求处理未成年人数据、家长同意和数据保留期限。

## 技术栈

- Next.js App Router
- Supabase Auth
- Supabase PostgreSQL
- PostgreSQL Row Level Security

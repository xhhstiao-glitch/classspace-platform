import type { Metadata } from "next";
import "./globals.css";
export const metadata: Metadata = { title: "班级星球 ClassSpace", description: "教师、学生和家长共同使用的班级管理平台" };
export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return <html lang="zh-CN"><body>{children}</body></html>;
}

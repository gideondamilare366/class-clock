export type ConsoleScope = "admin" | "super-admin";
export type NavigationItem = { label: string; href: string; description: string; group?: string };

export const adminNavigation: NavigationItem[] = [
  { label: "Overview", href: "/admin", description: "Operational summary" },
  { label: "Matric verification", href: "/admin/students", description: "Review and verify student identity" },
  { label: "Departments", href: "/admin/departments", description: "Department structure" },
  { label: "Courses", href: "/admin/courses", description: "Course catalogue and assignments" },
  { label: "Course Representatives", href: "/admin/course-representatives", description: "Assign and revoke class representatives" },
  { label: "Timetables", href: "/admin/timetables", description: "Class schedule administration" },
  { label: "Examinations", href: "/admin/examinations", description: "Examination scheduling" },
  { label: "Opportunities", href: "/admin/opportunities", description: "Student opportunity moderation and publishing" },
  { label: "Announcements", href: "/admin/announcements", description: "Academic communications" },
  { label: "Audit activity", href: "/admin/audit", description: "Operational activity history" },
];

export const superAdminNavigation: NavigationItem[] = [
  { group: "Overview", label: "Dashboard", href: "/super-admin", description: "Platform operations overview" },
  { group: "Platform", label: "Institutions", href: "/super-admin/institutions", description: "Institution registry and configuration" },
  { group: "Platform", label: "Administrators", href: "/super-admin/administrators", description: "Privileged administrator identities" },
  { group: "Security", label: "Access control", href: "/super-admin/access-control", description: "Roles and permission policy" },
  { group: "Monitoring", label: "Audit logs", href: "/super-admin/audit", description: "Privileged action history" },
  { group: "System", label: "Settings", href: "/super-admin/settings", description: "Platform configuration" },
];

export function getSectionTitle(scope: ConsoleScope, section: string): NavigationItem | undefined {
  const items = scope === "admin" ? adminNavigation : superAdminNavigation;
  return items.find((item) => item.href.split("/").at(-1) === section);
}

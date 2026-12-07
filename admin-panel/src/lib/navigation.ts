export type ConsoleScope = "admin" | "super-admin";
export type NavigationItem = { label: string; href: string; description: string };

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
  { label: "Overview", href: "/super-admin", description: "Platform governance overview" },
  { label: "Institutions", href: "/super-admin/institutions", description: "Institution-level configuration" },
  { label: "Administrators", href: "/super-admin/administrators", description: "Administrative identities" },
  { label: "Access control", href: "/super-admin/access-control", description: "Roles and permission policy" },
  { label: "System settings", href: "/super-admin/settings", description: "Platform configuration" },
  { label: "Audit logs", href: "/super-admin/audit", description: "Privileged action history" },
];

export function getSectionTitle(scope: ConsoleScope, section: string): NavigationItem | undefined {
  const items = scope === "admin" ? adminNavigation : superAdminNavigation;
  return items.find((item) => item.href.split("/").at(-1) === section);
}

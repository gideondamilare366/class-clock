import { Dashboard } from "@/components/dashboard";

export const metadata = { title: "Super Admin overview" };

export default function SuperAdminPage() {
  return <Dashboard scope="super-admin" />;
}

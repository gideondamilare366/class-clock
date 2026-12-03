import { Dashboard } from "@/components/dashboard";

export const metadata = { title: "Admin overview" };

export default function AdminPage() {
  return <Dashboard scope="admin" />;
}

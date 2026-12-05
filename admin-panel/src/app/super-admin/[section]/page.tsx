import { SectionPage } from "@/components/section-page";

export default async function SuperAdminSectionPage({ params }: { params: Promise<{ section: string }> }) {
  const { section } = await params;
  return <SectionPage scope="super-admin" section={section} />;
}

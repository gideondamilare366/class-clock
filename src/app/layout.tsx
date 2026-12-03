import type { Metadata, Viewport } from "next";
import { PwaControls } from "../components/pwa-controls";
import type { ReactNode } from "react";
import "./globals.css";

export const metadata: Metadata = {
  title: {
    default: "Class Clock | Your academic day, organised",
    template: "%s | Class Clock",
  },
  description:
    "Organise your courses, class timetable, study sessions, and academic routine in one student workspace.",
};

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  themeColor: "#10231d",
};

export default function RootLayout({
  children,
}: Readonly<{
  children: ReactNode;
}>) {
  return (
    <html lang="en">
      <body>
        {children}
        <PwaControls />
      </body>
    </html>
  );
}

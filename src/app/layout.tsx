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
  manifest: "/manifest.webmanifest",
  appleWebApp: {
    capable: true,
    title: "Class Clock",
    statusBarStyle: "black-translucent",
  },
  icons: {
    icon: [
      { url: "/icons/class-clock-192.png", sizes: "192x192", type: "image/png" },
      { url: "/icons/class-clock-512.png", sizes: "512x512", type: "image/png" },
    ],
    apple: [{ url: "/icons/class-clock-180.png", sizes: "180x180", type: "image/png" }],
  },
};

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  themeColor: "#0b1222",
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

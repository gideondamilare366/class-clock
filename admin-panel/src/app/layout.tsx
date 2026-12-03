import type { Metadata, Viewport } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: {
    default: "Class Clock Administration",
    template: "%s · Class Clock",
  },
  description: "Class Clock administrative workspace.",
  applicationName: "Class Clock",
  icons: {
    icon: "/icons/class-clock-mark.svg",
    apple: "/icons/class-clock-apple.svg",
  },
};

export const viewport: Viewport = {
  themeColor: "#142c23",
  colorScheme: "light",
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}

import type { MetadataRoute } from "next";

export default function manifest(): MetadataRoute.Manifest {
  return {
    id: "/",
    name: "Class Clock",
    short_name: "Class Clock",
    description: "Your academic day, organised.",
    start_url: "/",
    scope: "/",
    display: "standalone",
    display_override: ["standalone", "minimal-ui"],
    orientation: "any",
    background_color: "#f4f6f2",
    theme_color: "#122d23",
    icons: [
      {
        src: "/icons/class-clock.svg",
        sizes: "any",
        type: "image/svg+xml",
        purpose: "any",
      },
    ],
    categories: ["education", "productivity"],
  };
}

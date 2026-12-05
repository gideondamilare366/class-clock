import { describe, expect, it } from "vitest";
import manifest from "../../../app/manifest";

describe("Class Clock PWA manifest", () => {
  it("declares the student app as an installable standalone web app", () => {
    const config = manifest();

    expect(config.name).toBe("Class Clock");
    expect(config.short_name).toBe("Class Clock");
    expect(config.start_url).toBe("/");
    expect(config.scope).toBe("/");
    expect(config.display).toBe("standalone");
  });

  it("uses the established Class Clock brand colours", () => {
    const config = manifest();

    expect(config.theme_color).toBe("#122d23");
    expect(config.background_color).toBe("#f4f6f2");
  });

  it("declares the original 192px and 512px PNG app icons", () => {
    const config = manifest();
    const iconSizes = config.icons?.map((icon) => icon.sizes);

    expect(iconSizes).toContain("192x192");
    expect(iconSizes).toContain("512x512");
    expect(config.icons?.every((icon) => icon.type === "image/png")).toBe(true);
  });
});

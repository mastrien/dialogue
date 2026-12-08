import type React from "react";
import { resolveMediaUrl } from "@/api";
import type { TranslationKey } from "@/i18n";

export const WALLPAPER_PRESETS = [
  "none",
  "doodle",
  "indigo",
  "emerald",
  "amber",
  "rose",
] as const;

export function wallpaperLabelKey(preset: string): TranslationKey {
  switch (preset) {
    case "doodle":
      return "wallpaperDoodle";
    case "indigo":
      return "wallpaperIndigo";
    case "emerald":
      return "wallpaperEmerald";
    case "amber":
      return "wallpaperAmber";
    case "rose":
      return "wallpaperRose";
    case "none":
      return "wallpaperNone";
    default:
      return "wallpaperCustom";
  }
}

export function getWallpaperStyle(
  wallpaper: string | null | undefined,
  isDark: boolean
): React.CSSProperties {
  const val = wallpaper || "none";
  if (val.startsWith("media:")) {
    const filename = val.slice("media:".length);
    const url = resolveMediaUrl(filename);
    if (url) {
      const scrim = isDark ? "rgba(9,9,11,0.62)" : "rgba(255,255,255,0.65)";
      return {
        backgroundImage: `linear-gradient(${scrim}, ${scrim}), url("${url}")`,
        backgroundSize: "cover",
        backgroundPosition: "center",
      };
    }
  }
  switch (val) {
    case "doodle":
      return {
        backgroundImage: isDark
          ? "radial-gradient(rgba(161,161,170,0.16) 1px, transparent 1px), radial-gradient(rgba(99,102,241,0.12) 1px, transparent 1px)"
          : "radial-gradient(rgba(113,113,122,0.18) 1px, transparent 1px), radial-gradient(rgba(99,102,241,0.12) 1px, transparent 1px)",
        backgroundSize: "24px 24px",
        backgroundPosition: "0 0, 12px 12px",
      };
    case "indigo":
      return {
        backgroundImage: isDark
          ? "linear-gradient(135deg, rgba(49,46,129,0.38) 0%, rgba(15,23,42,0.55) 100%)"
          : "linear-gradient(135deg, rgba(224,231,255,0.85) 0%, rgba(238,242,255,0.55) 100%)",
      };
    case "emerald":
      return {
        backgroundImage: isDark
          ? "linear-gradient(135deg, rgba(6,78,59,0.36) 0%, rgba(9,9,11,0.5) 100%)"
          : "linear-gradient(135deg, rgba(209,250,229,0.8) 0%, rgba(236,253,245,0.5) 100%)",
      };
    case "amber":
      return {
        backgroundImage: isDark
          ? "linear-gradient(135deg, rgba(120,53,15,0.32) 0%, rgba(9,9,11,0.5) 100%)"
          : "linear-gradient(135deg, rgba(254,243,199,0.85) 0%, rgba(255,251,235,0.55) 100%)",
      };
    case "rose":
      return {
        backgroundImage: isDark
          ? "linear-gradient(135deg, rgba(136,19,55,0.32) 0%, rgba(9,9,11,0.5) 100%)"
          : "linear-gradient(135deg, rgba(255,228,230,0.85) 0%, rgba(255,241,242,0.55) 100%)",
      };
    default:
      return {};
  }
}

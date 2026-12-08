import React, { useEffect } from "react";
import { X } from "lucide-react";
import { resolveMediaUrl } from "@/api";

interface AvatarLightboxProps {
  open: boolean;
  name: string;
  avatarPath?: string | null;
  color?: string;
  onClose: () => void;
}

export const AvatarLightbox: React.FC<AvatarLightboxProps> = ({
  open,
  name,
  avatarPath,
  color = "#6366F1",
  onClose,
}) => {
  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open, onClose]);

  if (!open) return null;
  const url = resolveMediaUrl(avatarPath);
  const initials = name
    .split(" ")
    .filter(Boolean)
    .slice(0, 2)
    .map((p) => p[0]?.toUpperCase())
    .join("");

  return (
    <div
      onClick={onClose}
      className="fixed inset-0 z-[60] bg-black/85 backdrop-blur-sm flex flex-col items-center justify-center p-6 gap-4"
    >
      <button
        type="button"
        onClick={onClose}
        aria-label="Close"
        className="absolute top-5 right-5 p-2 rounded-full bg-white/10 hover:bg-white/20 text-white cursor-pointer transition-colors"
      >
        <X className="w-5 h-5" />
      </button>

      <div onClick={(e) => e.stopPropagation()} className="flex flex-col items-center gap-4">
        {url ? (
          <img
            src={url}
            alt={name}
            className="max-w-[80vw] max-h-[75vh] rounded-2xl object-contain shadow-2xl"
          />
        ) : (
          <div
            style={{ backgroundColor: color }}
            className="w-56 h-56 rounded-full flex items-center justify-center text-6xl font-bold text-white shadow-2xl"
          >
            {initials || "?"}
          </div>
        )}
        <p className="text-base font-semibold text-white">{name}</p>
      </div>
    </div>
  );
};

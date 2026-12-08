import React, { useEffect, useState } from "react";
import { open as openFileDialog } from "@tauri-apps/plugin-dialog";
import { Pencil, Trash2 } from "lucide-react";
import type { Character, ConversationSummary } from "@/types";
import { api } from "@/api";
import { t, type Language } from "@/i18n";
import { WALLPAPER_PRESETS, wallpaperLabelKey } from "@/lib/wallpaper";
import { SmoothAvatar, SmoothButton, SmoothModal } from "./smoothui/Primitives";

interface ProfileModalProps {
  open: boolean;
  lang: Language;
  summary: ConversationSummary;
  characters: Character[];
  onClose: () => void;
  onEdit: () => void;
  onClearHistory: () => Promise<void>;
  onChangeWallpaper?: (wallpaper: string) => Promise<void>;
  onOpenAvatar: (target: {
    name: string;
    avatarPath?: string | null;
    color: string;
  }) => void;
}

export const ProfileModal: React.FC<ProfileModalProps> = ({
  open,
  lang,
  summary,
  characters,
  onClose,
  onEdit,
  onClearHistory,
  onChangeWallpaper,
  onOpenAvatar,
}) => {
  const [confirmClear, setConfirmClear] = useState(false);

  useEffect(() => {
    setConfirmClear(false);
  }, [open, summary.conversation.id]);

  const isDirect = summary.conversation.kind === "direct";
  const charMap = new Map(characters.map((c) => [c.id, c]));
  const members = summary.member_ids
    .map((id) => charMap.get(id))
    .filter((c): c is Character => Boolean(c));

  const title = isDirect
    ? summary.character?.name ?? "?"
    : summary.conversation.name;
  const bio = isDirect
    ? summary.character?.description ?? ""
    : summary.conversation.description;
  const avatarPath = isDirect
    ? summary.character?.avatar_path
    : summary.conversation.avatar_path;
  const color = isDirect
    ? summary.character?.bubble_color ?? "#6366F1"
    : "#10B981";

  return (
    <SmoothModal
      open={open}
      onClose={onClose}
      title={t(lang, isDirect ? "profileInfo" : "groupInfo")}
    >
      <div className="space-y-4">
        <div className="flex flex-col items-center text-center gap-2.5">
          <button
            type="button"
            onClick={() => onOpenAvatar({ name: title, avatarPath, color })}
            className="rounded-full cursor-pointer hover:opacity-90 transition-opacity"
          >
            <SmoothAvatar
              name={title}
              avatarPath={avatarPath}
              color={color}
              size="lg"
            />
          </button>
          <div>
            <h3 className="text-base font-semibold text-zinc-900 dark:text-zinc-100">
              {title}
            </h3>
            {!isDirect && (
              <p className="text-xs text-zinc-500">
                {members.length} {t(lang, "groupMembersCount")}
              </p>
            )}
          </div>
        </div>

        {bio.trim().length > 0 && (
          <div className="rounded-xl bg-zinc-100 dark:bg-zinc-800/60 p-3 space-y-1">
            <span className="text-[11px] font-semibold uppercase tracking-wide text-zinc-500">
              {t(lang, "bio")}
            </span>
            <p className="text-sm text-zinc-700 dark:text-zinc-200 whitespace-pre-wrap">
              {bio}
            </p>
          </div>
        )}

        {!isDirect && members.length > 0 && (
          <div className="space-y-1.5">
            <span className="text-xs font-medium text-zinc-500">
              {t(lang, "members")}
            </span>
            <div className="max-h-40 overflow-y-auto space-y-1.5">
              {members.map((m) => (
                <div
                  key={m.id}
                  onClick={() =>
                    onOpenAvatar({
                      name: m.name,
                      avatarPath: m.avatar_path,
                      color: m.bubble_color,
                    })
                  }
                  className="flex items-center gap-2.5 px-2.5 py-1.5 rounded-xl bg-zinc-100 dark:bg-zinc-800/50 hover:bg-zinc-200/70 dark:hover:bg-zinc-800 cursor-pointer transition-colors"
                >
                  <SmoothAvatar
                    name={m.name}
                    avatarPath={m.avatar_path}
                    color={m.bubble_color}
                    size="sm"
                  />
                  <span className="text-sm text-zinc-800 dark:text-zinc-200 truncate">
                    {m.name}
                  </span>
                </div>
              ))}
            </div>
          </div>
        )}

        {onChangeWallpaper && (
          <div className="space-y-1.5">
            <span className="text-xs font-medium text-zinc-500">
              {t(lang, "wallpaper")}
            </span>
            <div className="flex flex-wrap gap-1.5">
              <SmoothButton
                type="button"
                size="sm"
                variant={!summary.conversation.wallpaper ? "primary" : "outline"}
                onClick={() => onChangeWallpaper("")}
              >
                {t(lang, "wallpaperDefault")}
              </SmoothButton>
              {WALLPAPER_PRESETS.map((preset) => (
                <SmoothButton
                  key={preset}
                  type="button"
                  size="sm"
                  variant={
                    summary.conversation.wallpaper === preset
                      ? "primary"
                      : "outline"
                  }
                  onClick={() => onChangeWallpaper(preset)}
                >
                  {t(lang, wallpaperLabelKey(preset))}
                </SmoothButton>
              ))}
              <SmoothButton
                type="button"
                size="sm"
                variant={
                  summary.conversation.wallpaper?.startsWith("media:")
                    ? "primary"
                    : "outline"
                }
                onClick={async () => {
                  const file = await openFileDialog({
                    multiple: false,
                    filters: [
                      {
                        name: "Images",
                        extensions: ["png", "jpg", "jpeg", "webp"],
                      },
                    ],
                  });
                  if (typeof file === "string") {
                    const saved = await api.importMediaFile(file);
                    await onChangeWallpaper(`media:${saved}`);
                  }
                }}
              >
                {t(lang, "wallpaperCustom")}
              </SmoothButton>
            </div>
          </div>
        )}

        {confirmClear ? (
          <div className="rounded-xl border border-rose-500/30 bg-rose-500/10 p-3 space-y-2.5">
            <p className="text-xs text-rose-500 font-medium">
              {t(lang, "confirmClearHistory")}
            </p>
            <div className="flex justify-end gap-2">
              <SmoothButton
                type="button"
                variant="ghost"
                size="sm"
                onClick={() => setConfirmClear(false)}
              >
                {t(lang, "cancel")}
              </SmoothButton>
              <SmoothButton
                type="button"
                variant="danger"
                size="sm"
                onClick={async () => {
                  await onClearHistory();
                  setConfirmClear(false);
                  onClose();
                }}
              >
                {t(lang, "clearHistory")}
              </SmoothButton>
            </div>
          </div>
        ) : (
          <div className="flex items-center justify-between pt-2">
            <SmoothButton
              type="button"
              variant="danger"
              size="sm"
              onClick={() => setConfirmClear(true)}
            >
              <Trash2 className="w-3.5 h-3.5" />
              {t(lang, "clearHistory")}
            </SmoothButton>
            <SmoothButton
              type="button"
              size="sm"
              onClick={() => {
                onClose();
                onEdit();
              }}
            >
              <Pencil className="w-3.5 h-3.5" />
              {t(lang, "edit")}
            </SmoothButton>
          </div>
        )}
      </div>
    </SmoothModal>
  );
};

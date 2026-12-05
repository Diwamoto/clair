// Clair Design System — props of window.Clair.* (documentation; not type-checked).
import type { ReactNode, CSSProperties } from "react";

type Base = { className?: string; style?: CSSProperties };
type GroupColor = "blue" | "green" | "amber" | "red" | "purple" | "gray" | `#${string}`;

export interface IconProps { name: string; size?: number; weight?: number; label?: string; style?: CSSProperties }
export interface FileIconProps { path: string; size?: number; ink?: string; folder?: boolean; open?: boolean }
export interface ProviderIconProps { provider: "Claude Code" | "Codex" | "OpenCode" | string; size?: number }
export interface WallpaperProps extends Base { children?: ReactNode }
export interface GlassPanelProps extends Base { variant?: "panel" | "sheet" | "palette" | "reading" | "pane"; focused?: boolean; children?: ReactNode }

export interface ButtonProps extends Base { variant?: "primary" | "normal" | "quiet" | "solid"; destructive?: boolean; icon?: string; disabled?: boolean; ariaLabel?: string; onClick?: () => void; children?: ReactNode }
export interface IconButtonProps extends Base { icon: string; label: string; on?: boolean; size?: number; onClick?: () => void }
export interface SegmentedProps { options: string[]; value: string; onChange?: (value: string) => void; label?: string }
export interface SwitchProps { on: boolean; onChange?: (on: boolean) => void; label: string }
export interface TextFieldProps extends Base { placeholder?: string; value?: string; multiline?: boolean; rows?: number; sidebar?: boolean; label?: string }
export interface SearchFieldProps { placeholder?: string; shortcut?: string; style?: CSSProperties }

export interface FileTabProps { name: string; path?: string; selected?: boolean; dirty?: boolean; hovered?: boolean; icon?: string; provider?: string; width?: "fixed" | "fill" | "icon" }
export interface TabGroupProps { name: string; color: GroupColor; active?: boolean; folded?: boolean; waiting?: number; vertical?: boolean; tabs?: FileTabProps[] }
export interface ScreenSwitchProps { board?: boolean; waiting?: boolean; compact?: boolean }
export interface TitlebarProps { groups: TabGroupProps[]; board?: boolean; waiting?: boolean; palette?: boolean; settings?: boolean; style?: CSSProperties }

export interface ActivityBarProps { active: "folder" | "browser" | "tools" | "changes" | "agents" | "debug" }
export interface StatusItemProps { capsule?: boolean; icon?: string; tone?: "attention" | "danger"; dot?: boolean; children?: ReactNode }
export interface StatusBarProps { left?: (StatusItemProps & { text: string })[]; right?: (StatusItemProps & { text: string })[]; style?: CSSProperties }

export interface SidebarPanelProps { title?: string; width?: number; style?: CSSProperties; children?: ReactNode }
export interface SidebarRowProps { label: string; depth?: number; selected?: boolean; chevron?: boolean; icon?: string; file?: string; folder?: boolean; open?: boolean; ink?: string; iconInk?: string; strong?: boolean; detail?: string; trailing?: ReactNode; tall?: boolean }
export interface SidebarHeadingProps { title: string; open?: boolean; accessory?: ReactNode }
export interface SidebarNoteProps { children?: ReactNode }
export interface SidebarActionProps { icon: string; title: string }

export interface PaneProps { label?: string; icon?: string; path?: string; provider?: string; focused?: boolean; header?: boolean; style?: CSSProperties; children?: ReactNode }
export interface PaneHeaderProps { label: string; icon?: string; path?: string; provider?: string; focused?: boolean; hovered?: boolean }
export interface PaneStackHeaderProps { tabs: { label: string; icon?: string; path?: string; provider?: string }[]; selected?: number; focused?: boolean }

export interface SettingsCardProps { title: string; children?: ReactNode }
export interface SettingsRowProps { title: string; note?: string; children?: ReactNode }
export interface SettingsFieldProps { children?: ReactNode }

// ---- Overlays, editor popups, agent surfaces (pass 2) ----
export interface ScrimProps { strong?: boolean; style?: CSSProperties; children?: ReactNode }
export type MenuEntry = "-" | { color: string } | { label: string; shortcut?: string; disabled?: boolean; destructive?: boolean; submenu?: boolean; active?: boolean };
export interface MenuProps { title?: string; sub?: string; entries: MenuEntry[]; style?: CSSProperties }
export interface DialogProps { title: string; message?: string; initial?: string; confirm?: string; style?: CSSProperties }
export interface CommandPaletteProps { query?: string; rows: { title?: string; detail?: string; path?: string; icon?: string; keys?: string; hint?: string }[]; selected?: number; mode?: "commands" | "files"; style?: CSSProperties }
export interface NoticeCardProps { title: string; time?: string; fact: string; body?: string; failed?: boolean; read?: boolean; closable?: boolean; bare?: boolean }
export interface NoticeMoreProps { count: number }
export interface NoticePanelProps { items: NoticeCardProps[]; style?: CSSProperties }
export interface UpdateToastProps { version?: string; installing?: boolean }
export interface PopoverProps { title?: string; rows?: ({ label: string; value: ReactNode } | ReactNode)[]; style?: CSSProperties; children?: ReactNode }
export interface ApprovalCardProps { id: string; input?: Record<string, string | number | boolean>; risk?: string; destructive?: boolean; seconds?: number }
export interface PermissionCardProps { tool?: string; detail: string; verdict?: string; canAlways?: boolean }
export interface DecisionSheetProps { title?: string; answered?: boolean; style?: CSSProperties;
  questions: { prompt: string; context?: string; kind?: "single" | "multi" | "text"; options?: { label: string; detail?: string; recommended?: boolean; picked?: boolean }[] }[] }
export interface FindBarProps { query?: string; status?: string; caseSensitive?: boolean; regex?: boolean; options?: boolean; replace?: string; replaceOpen?: boolean }
export interface EditorPopupProps { kind: "completion" | "hover" | "signature" | "actions" | "rename"; items?: { label: string; detail?: string; icon?: string }[]; selected?: number;
  text?: string; head?: string; param?: string; tail?: string; doc?: string; value?: string; style?: CSSProperties }
export interface QuickLookProps { title: string; status?: string; project?: string; color?: string; live?: boolean; style?: CSSProperties; children?: ReactNode }
export interface ReviewCommentProps { kind?: "thread" | "add" | "compose"; comments?: string[]; draft?: string; style?: CSSProperties }
export interface SystemAlertProps { title: string; message?: string; buttons?: string[] }
export interface PairingPanelProps { issued?: boolean; code?: string; fingerprint?: string; expires?: string }

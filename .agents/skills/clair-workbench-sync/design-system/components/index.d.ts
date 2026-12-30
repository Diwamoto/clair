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

export interface FileTabProps { name: string; path?: string; selected?: boolean; dirty?: boolean; repo?: { name: string; color: GroupColor }; hovered?: boolean; icon?: string; provider?: string; width?: "fixed" | "fill" | "icon" }
export interface TabGroupProps { name: string; color: GroupColor; active?: boolean; folded?: boolean; waiting?: number; vertical?: boolean; tabs?: FileTabProps[] }
export interface ScreenSwitchProps { board?: boolean; waiting?: boolean; compact?: boolean }
/** The tab column (Titlebar is its old name, kept for the screens that mount it). */
export interface TitlebarProps { groups?: TabGroupProps[]; tabs?: FileTabProps[]; board?: boolean; waiting?: boolean; palette?: boolean; settings?: boolean; style?: CSSProperties }

export interface ActivityBarProps { active: "folder" | "browser" | "tools" | "changes" | "agents" | "debug" }
export interface StatusItemProps { capsule?: boolean; icon?: string; provider?: string; meter?: number; tone?: "attention" | "danger"; dot?: boolean; children?: ReactNode }
export interface StatusBarProps { left?: (StatusItemProps & { text: string })[]; right?: (StatusItemProps & { text: string })[]; style?: CSSProperties }

export type SidebarView = "mate" | "files" | "search" | "changes" | "tools" | "more" | "settings";
export interface SidebarViewsProps { on?: SidebarView; folded?: boolean; waiting?: boolean }
export interface SidebarPanelProps { view?: SidebarView; folded?: boolean; waiting?: boolean; title?: string; icon?: string; badge?: number; chip?: string; trailing?: ReactNode; foot?: ReactNode; width?: number; style?: CSSProperties; children?: ReactNode }
export interface SidebarRowProps { label: string; depth?: number; selected?: boolean; chevron?: boolean; icon?: string; file?: string; folder?: boolean; open?: boolean; ink?: string; iconInk?: string; strong?: boolean; detail?: string; trailing?: ReactNode; tall?: boolean; leaf?: boolean; avatar?: { name: string; color?: GroupColor } }
export interface SidebarHeadingProps { title: string; count?: number; open?: boolean; accessory?: ReactNode }
export interface SidebarStateProps { icon: string; tint?: string; title: string; detail?: string }
export interface SidebarNoteProps { children?: ReactNode }
export interface SidebarActionProps { icon: string; title: string }

export interface PaneProps { label?: string; icon?: string; path?: string; provider?: string; focused?: boolean; header?: boolean; style?: CSSProperties; children?: ReactNode }
export interface PaneHeaderProps { label: string; icon?: string; path?: string; provider?: string; focused?: boolean; hovered?: boolean }
export interface PaneStackHeaderProps { tabs: { label: string; icon?: string; path?: string; provider?: string }[]; selected?: number; focused?: boolean }

export interface SettingsSectionIconProps { section: string; size?: number }
export interface SettingsInspectorProps { section?: string; panel?: boolean; query?: string; style?: CSSProperties; children?: ReactNode }
export interface SettingsCardProps { title: string; children?: ReactNode }
export interface SettingsModeBadgeProps { style?: CSSProperties }
export interface SettingsRowProps { title: string; note?: string; children?: ReactNode }
export interface SettingsFieldProps { children?: ReactNode }

// ---- Overlays, editor popups, agent surfaces (pass 2) ----
export interface ScrimProps { strong?: boolean; style?: CSSProperties; children?: ReactNode }
export type MenuEntry = "-" | { color: string } | { label: string; shortcut?: string; disabled?: boolean; destructive?: boolean; submenu?: boolean; active?: boolean };
export interface MenuProps { title?: string; sub?: string; entries: MenuEntry[]; style?: CSSProperties }
export interface DialogProps { title: string; message?: string; initial?: string; confirm?: string; style?: CSSProperties }
export interface CommandPaletteProps { query?: string; rows: { title?: string; detail?: string; path?: string; icon?: string; keys?: string; hint?: string; slug?: string }[]; selected?: number; mode?: "commands" | "files" | "repositories" | "branches" | "languages" | "symbols"; style?: CSSProperties }
export interface NoticeCardProps { title: string; time?: string; fact: string; body?: string; failed?: boolean; read?: boolean; closable?: boolean; bare?: boolean }
export interface NoticeMoreProps { count: number }
export interface NoticePanelProps { items: NoticeCardProps[]; style?: CSSProperties }
export interface UpdateToastProps { version?: string; installing?: boolean }
export interface PaneMinimapProps { state?: "peek" | "open"; panes?: { x: number; y: number; w: number; h: number; icon?: string; focused?: boolean }[]; view?: { x: number; w: number }; ratio?: number; style?: CSSProperties }
export interface PopoverProps { title?: string; icon?: string; provider?: string; tint?: "attention" | "danger" | "success"; badge?: number; chip?: string; chipDot?: "success" | "attention" | "danger";
  hint?: string; meta?: string; actions?: ReactNode; style?: CSSProperties; children?: ReactNode }
export interface PopoverSectionProps { label: string; icon?: string; count?: number }
export interface PopoverRowProps { icon?: string; tint?: "attention" | "danger" | "success"; lead?: string; trail?: string; children?: ReactNode }
export interface ApprovalCardProps { id: string; input?: Record<string, string | number | boolean>; risk?: string; destructive?: boolean; seconds?: number }
export interface PermissionCardProps { tool?: string; detail: string; verdict?: string; canAlways?: boolean }
export interface DecisionSheetProps { title?: string; background?: string; style?: CSSProperties;
  queue?: { prompt: string; status?: "open" | "waiting" | "replied" | "returned" | "answered" | "delegated"; current?: boolean }[];
  question?: { prompt: string; kicker?: string; context?: string; impact?: string; kind?: "single" | "multi" | "text"; reason?: string; own?: boolean;
    options?: { label: string; detail?: string; recommended?: boolean; picked?: boolean; hovered?: boolean; look?: ReactNode }[]; thread?: { owner?: boolean; text: string }[] };
  mode?: "consult" | "sendBack"; reason?: string; draft?: string; decided?: boolean; finished?: "answered" | "rewriting"; summary?: string; decisions?: { prompt: string; choice: string }[] }
export interface FindBarProps { query?: string; status?: string; caseSensitive?: boolean; regex?: boolean; options?: boolean; replace?: string; replaceOpen?: boolean }
export interface EditorPopupProps { kind: "completion" | "hover" | "signature" | "actions" | "rename"; items?: { label: string; detail?: string; icon?: string }[]; selected?: number;
  text?: string; head?: string; param?: string; tail?: string; doc?: string; value?: string; style?: CSSProperties }
export interface QuickLookProps { title: string; status?: string; project?: string; color?: string; live?: boolean; style?: CSSProperties; children?: ReactNode }
export interface ReviewCommentProps { kind?: "thread" | "add" | "compose"; comments?: string[]; draft?: string; style?: CSSProperties }
export interface SystemAlertProps { title: string; message?: string; buttons?: string[] }
export interface PairingPanelProps { issued?: boolean; code?: string; fingerprint?: string; expires?: string }

// ---- Content (pass 3) ----
type CodeLine = string | [("kw" | "type" | "func" | "string" | "number" | "comment" | "bright" | ""), string][];
export interface BreadcrumbProps { path: string; closable?: boolean }
export interface CodeViewProps { lines: CodeLine[]; start?: number; caret?: number; caretCol?: boolean; breakpoints?: number[]; debugLine?: number; selected?: number[];
  marks?: Record<number, "error" | "warning">; numbers?: boolean; minimap?: boolean; visible?: number; style?: CSSProperties }
export interface DiffViewProps { path?: string; rows: { k: "+" | "-" | " " | "@@" | "fold"; old?: number; new?: number; text?: CodeLine; count?: number }[]; side?: string; staged?: boolean; header?: boolean; style?: CSSProperties }
export interface TerminalProps { lines: (string | [string, string][])[]; style?: CSSProperties }
export interface ChatTurnProps { kind: "user" | "assistant" | "tools" | "thinking" | "status" | "working"; text?: string; paragraphs?: string[]; summary?: string;
  tools?: { name: string; summary?: string; icon?: string; error?: boolean }[]; open?: boolean; title?: string; elapsed?: string; error?: boolean }
export interface ChatComposerProps { text?: string; placeholder?: string; mode?: string; context?: string; model?: string; effort?: string; running?: boolean; style?: CSSProperties }
export interface AgentRowProps { provider?: string; state?: "waiting" | "working" | "done" | "stopped" | "idle"; title: string; detail?: string; elapsed?: string; selected?: boolean }
export interface BoardColumnProps { title: string; count?: number; width?: number; style?: CSSProperties; children?: ReactNode }
export interface BoardCardProps { title: string; state?: "running" | "blocked" | "done" | "failed"; asking?: number; project?: string; agent?: boolean; screen?: string; note?: string; checked?: string; output?: string; pending?: string; pr?: string; ci?: "passing" | "failing" | "pending" | "none" | "merged" | "closed"; selected?: boolean }
export interface BoardChipProps { on?: boolean; dot?: string; count?: number; menu?: boolean; children?: ReactNode }
export interface CommitRowProps { lanes?: number; lane?: number; passing?: number[]; merges?: number[]; parents?: number[]; first?: boolean; last?: boolean; head?: boolean;
  hash: string; refs?: string[]; subject: string; author: string; date: string; selected?: boolean }
export interface FileColumnProps { rows: { name: string; folder?: boolean; date?: string; selected?: boolean; trail?: boolean; hidden?: boolean }[]; note?: string }
export interface HTMLToolCardProps { name: string; builtin?: boolean; style?: CSSProperties; children?: ReactNode }
export interface HomeProps { rows?: [string, string][]; style?: CSSProperties }

// ---- Mate ----
type RequestState = "inbox" | "running" | "blocked" | "done" | "failed";
type CIState = "passing" | "failing" | "pending" | "none" | "merged" | "closed";
export interface MateAvatarProps { name: string; color?: GroupColor; person?: boolean; state?: RequestState; size?: number }
export interface MateStateProps { state: RequestState }
export interface MateRowProps { title: string; time?: string; who?: string; project?: string; color?: GroupColor; provider?: string; state?: RequestState; detail?: string;
  ask?: { lead: string; text?: string; options?: string[] }; unread?: boolean; selected?: boolean; folded?: boolean }
export interface MateThreadHeaderProps { title: string; who?: string; style?: CSSProperties }
export interface MessageRowProps { author?: string; mate?: boolean; project?: string; color?: GroupColor; state?: RequestState; time?: string; text?: string; worked?: string; steps?: string[]; children?: ReactNode }
export interface MateWorkingProps { who: string; project?: string; color?: GroupColor; time?: string; doing?: string; icon?: string }
export interface MateReportProps { failed?: boolean; title?: string; note?: string; checked?: string; output?: string; pending?: string; pr?: string; ci?: CIState; files?: string[] }
export interface MateFileProps { name: string; on?: boolean }
export interface MateApprovalProps { screen: string }
export interface MateQuestionProps { prompt: string; of?: string; folded?: boolean; kind?: "single" | "multi" | "text"; context?: string; impact?: string; background?: string; material?: boolean; reason?: string;
  options?: { label: string; detail?: string; recommended?: boolean; picked?: boolean; look?: boolean }[]; own?: boolean; answer?: string; note?: string;
  thread?: { name: string; owner?: boolean; text: string }[]; waiting?: string; mode?: "consult" | "sendBack"; draft?: string; ready?: boolean; style?: CSSProperties }
export interface MateStandingProps { state: RequestState; files?: number; subagents?: number; context?: number; terminal?: boolean; style?: CSSProperties }
export interface MateReplyProps { text?: string; placeholder?: string; focused?: boolean; running?: boolean; terminal?: boolean; model?: string; effort?: string; style?: CSSProperties; children?: ReactNode }
type AskMate = { name: string; project: string; color?: GroupColor; status?: string };
export interface MateAskBarProps { mate?: AskMate; text?: string; mates?: AskMate[]; recent?: { title: string; name: string; color?: GroupColor; state?: RequestState }[]; picks?: AskMate[]; selected?: number;
  along?: { title: string; detail: string; on?: boolean }[]; style?: CSSProperties }
export interface MateSentToastProps { name: string; project: string; color?: GroupColor; title: string; style?: CSSProperties }

// ---- Changes ----
type ChangedFile = { path: string; badge?: "U" | "A" | "M" | "D"; selected?: boolean };
export interface ChangesListProps { message?: string; staged?: ChangedFile[]; changes?: ChangedFile[] }

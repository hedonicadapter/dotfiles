// Compositor-agnostic shell state. Backends write it, widgets read it via
// ../compositor.ts.
import { createState } from "ags";

export type Workspace = {
  id: number;
  // Order within its output
  idx: number;
  name: string | null;
  output: string | null;
  is_active: boolean;
  is_focused: boolean;
  is_urgent: boolean;
};

export type Window = {
  title: string | null;
  app_id: string | null;
};

export type Keybind = {
  key: string;
  description: string;
};

export type Backend = {
  connect(): void;
  focusWorkspace(id: number): void;
  loadKeybinds(): Keybind[];
};

export const [workspaces, setWorkspaces] = createState<Workspace[]>([]);
export const [focusedWorkspace, setFocusedWorkspace] =
  createState<Workspace | null>(null);
export const [focusedOutput, setFocusedOutput] = createState<string | null>(null);
export const [focusedWindow, setFocusedWindow] = createState<Window | null>(null);
// Modal state for the bar: niri overview, Hyprland submap
export const [mode, setMode] = createState("NORMAL");
export const [keyboardLayout, setKeyboardLayout] = createState("");
// Outputs whose active window is maximized to the edges or fullscreen
export const [fillingOutputs, setFillingOutputs] = createState<string[]>([]);
// The compositor is streaming a screen or window to some app
export const [screencasting, setScreencasting] = createState(false);

// Per output: which sides have windows beyond what is on screen. Left/right:
// niri columns scrolled out of view. Top/bottom: workspaces with windows
// above/below the active one
export type Sides = {left: boolean; right: boolean; top: boolean; bottom: boolean};
export const [offscreen, setOffscreen] = createState<Record<string, Sides>>({});

let lastOffscreen = "";
export function publishOffscreen(byOutput: Record<string, Sides>) {
  const key = JSON.stringify(
    Object.keys(byOutput).sort().map((o) => [o, byOutput[o]]),
  );
  if (key === lastOffscreen) return;
  lastOffscreen = key;
  setOffscreen(byOutput);
}

// Workspaces with windows before/after the active one on its output, by idx
export function verticalSides(
  onOutput: {idx: number; is_active: boolean; windows: number}[],
): Pick<Sides, "top" | "bottom"> {
  const active = onOutput.find((ws) => ws.is_active);
  if (!active) return {top: false, bottom: false};
  return {
    top: onOutput.some((ws) => ws.windows > 0 && ws.idx < active.idx),
    bottom: onOutput.some((ws) => ws.windows > 0 && ws.idx > active.idx),
  };
}

let lastFilling = "";
export function publishFillingOutputs(outputs: string[]) {
  const key = [...outputs].sort().join(",");
  if (key === lastFilling) return;
  lastFilling = key;
  setFillingOutputs(outputs);
}

export function publishWorkspaces(list: Workspace[]) {
  // Derived state first — subscribers of `workspaces` read it in the same tick
  const focused = list.find((ws) => ws.is_focused) ?? null;
  setFocusedWorkspace(focused);
  if (focused?.output) setFocusedOutput(focused.output);

  setWorkspaces(list);
}

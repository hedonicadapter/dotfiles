// Edge flash state shared by the straight frame (Outline.tsx) and the CRT
// tube frame (Tube.tsx): the side pushed against with directional focus,
// held briefly. Shown on the focused output only
import { createState } from "ags";
import { timeout } from "ags/time";
import { timing } from "../animations";

export const SIDES = ["left", "right", "top", "bottom"] as const;
export type Side = (typeof SIDES)[number];

const EDGE_HOLD_MS = timing("edgeFlash")?.holdMs ?? 160;

const [edge, setEdge] = createState<Side | null>(null);
export { edge };
let clearEdge: ReturnType<typeof timeout> | null = null;

export function flashEdge(side: string) {
  if (!(SIDES as readonly string[]).includes(side)) return;
  clearEdge?.cancel();
  setEdge(side as Side);
  clearEdge = timeout(EDGE_HOLD_MS, () => setEdge(null));
}

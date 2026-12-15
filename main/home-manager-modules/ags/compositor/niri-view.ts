// Where niri's view sits on a workspace's row of columns. niri's IPC gives
// each tiled window's column and tile width but not the scroll position, so
// this repeats niri's own rule (src/layout/scrolling.rs, niri 26.04) for
// center-focused-column "on-overflow" plus always-center-single-column.
// Exact for keyboard focus, column moves and resizes; a touchpad or mouse
// scroll of the view is invisible over IPC and goes unnoticed until the next
// focus change.

export type Column = {x: number; width: number};

// Left edge of the working area, in the same coordinates as column x
export type ViewState = {offset: number; activeWindow: number};

// Columns from tiled windows: pos is niri's 1-based [column, tile]
export function columnsFrom(
  tiles: {id: number; pos: [number, number]; width: number}[],
  gaps: number,
): {columns: Column[]; columnOf: Map<number, number>} {
  const widths: number[] = [];
  const columnOf = new Map<number, number>();
  for (const tile of tiles) {
    const idx = tile.pos[0] - 1;
    widths[idx] = Math.max(widths[idx] ?? 0, tile.width);
    columnOf.set(tile.id, idx);
  }

  const columns: Column[] = [];
  let x = 0;
  for (const width of widths) {
    columns.push({x, width: width ?? 0});
    x += (width ?? 0) + gaps;
  }
  return {columns, columnOf};
}

// compute_new_view_offset: leave the view if the column is fully visible,
// otherwise align it to whichever side moves the view less
function fit(cur: number, viewWidth: number, col: Column, gaps: number) {
  if (viewWidth <= col.width) return col.x;

  const padding = Math.min(Math.max((viewWidth - col.width) / 2, 0), gaps);
  const left = col.x - padding;
  const right = col.x + col.width + padding;

  if (cur <= left && right <= cur + viewWidth) return cur;
  return Math.abs(cur - left) <= Math.abs(cur + viewWidth - right)
    ? left
    : right - viewWidth;
}

function centered(cur: number, viewWidth: number, col: Column, gaps: number) {
  if (viewWidth <= col.width) return fit(cur, viewWidth, col, gaps);
  return col.x - (viewWidth - col.width) / 2;
}

// New left edge of the view after `active` became (or stayed) the active
// column; `prev` is the column active before, if it still exists
export function viewLeft(
  columns: Column[],
  active: number,
  prev: number | undefined,
  cur: number,
  viewWidth: number,
  gaps: number,
): number {
  const col = columns[active];
  if (columns.length <= 1) return centered(cur, viewWidth, col, gaps);
  if (prev === undefined || prev === active)
    return fit(cur, viewWidth, col, gaps);

  // The neighbour on the side focus came from stands in for the old column
  const source =
    prev > active
      ? Math.min(active + 1, columns.length - 1)
      : Math.max(active - 1, 0);
  const src = columns[source];
  const total =
    (src.x < col.x ? col.x - src.x + col.width : src.x - col.x + src.width) +
    gaps * 2;

  return total <= viewWidth
    ? fit(cur, viewWidth, col, gaps)
    : centered(cur, viewWidth, col, gaps);
}

// Moves the view for the current layout and says which sides have columns
// not fully on screen. `state` is what the previous call returned for this
// workspace
export function horizontalSides(
  columns: Column[],
  columnOf: Map<number, number>,
  activeWindow: number | null,
  state: ViewState | undefined,
  viewWidth: number,
  gaps: number,
): {left: boolean; right: boolean; state: ViewState | undefined} {
  const active = activeWindow === null ? undefined : columnOf.get(activeWindow);
  // Nothing tiled, or a floating window is active: the view doesn't move
  if (active === undefined || columns.length === 0)
    return {left: false, right: false, state};

  const prev = state ? columnOf.get(state.activeWindow) : undefined;
  // niri keeps the view's offset from the active column while the row changes
  const anchor = columns[prev ?? active];
  const cur = state ? anchor.x + state.offset : columns[active].x - gaps;

  const left = viewLeft(columns, active, prev, cur, viewWidth, gaps);
  const last = columns[columns.length - 1];
  // Half a pixel of slack for fractional logical sizes
  return {
    left: columns[0].x < left - 0.5,
    right: last.x + last.width > left + viewWidth + 0.5,
    state: {offset: left - columns[active].x, activeWindow: activeWindow!},
  };
}

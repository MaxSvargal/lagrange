// The scroll film's pure half (design/FR-421): which offsets to shoot, how much
// a page's look depends on its scripts, and the two films under a deadline.

export const FILM_STEP = 0.75;
export const FILM_CAP = 24;
const WORST = 3;
const WORST_FLOOR = 0.05;

export function offsets(scrollHeight, viewport, step = FILM_STEP, cap = FILM_CAP) {
  const last = Math.max(0, Math.floor(scrollHeight - viewport));
  if (last === 0) return [0];

  const stride = Math.max(1, Math.ceil(Math.max(Math.round(viewport * step), last / (cap - 1))));
  const list = [];
  for (let y = 0; y < last && list.length < cap - 1; y += stride) list.push(y);
  list.push(last);
  return list;
}

export function dependence(run, bare) {
  const bareAt = new Map(bare.map((shot) => [shot.offset, shot.distance]));
  const rows = run.map((shot) => ({
    offset: shot.offset,
    distance: Math.max(shot.distance, bareAt.get(shot.offset) ?? 0),
  }));
  if (rows.length === 0) return { dependence: 0, worst: [] };

  const mean = rows.reduce((sum, row) => sum + row.distance, 0) / rows.length;
  const worst = rows
    .filter((row) => row.distance > WORST_FLOOR)
    .sort((a, b) => b.distance - a.distance || a.offset - b.offset)
    .slice(0, WORST)
    .map((row) => row.offset);

  return { dependence: Number(Math.min(1, mean).toFixed(3)), worst };
}

export async function takeFilms({ offsets: list, shoot, now, deadline }) {
  const out = { run: [], bare: [], cut_short: [] };

  for (const offset of list) {
    if (now() >= deadline) break;
    out.run.push(await shoot("run", offset));
  }
  if (out.run.length < list.length) out.cut_short.push(`run film (${out.run.length} of ${list.length})`);

  if (out.run.length === 0 || now() >= deadline) {
    out.cut_short.push("bare film");
    return out;
  }

  for (const shot of out.run) {
    if (now() >= deadline) {
      out.cut_short.push(`bare film (${out.bare.length} of ${out.run.length})`);
      break;
    }
    out.bare.push(await shoot("bare", shot.offset));
  }
  return out;
}

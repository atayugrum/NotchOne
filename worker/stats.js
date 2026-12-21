// Daily totals by country, referrer and app build only: no IP address, cookie or other identifier is stored.
const bots = /bot|crawl|spider|slurp|preview|facebookexternalhit|curl|wget|python|headless/i;
const days = 30;
// The first day the filtered counts below exist.
const countedSince = "2026-12-20";

export function record(context, metric, value) {
  const day = new Date().toISOString().slice(0, 10);
  const write = context.env.DB.prepare(
    "INSERT INTO counts (day, metric, value, n) VALUES (?, ?, ?, 1) " +
      "ON CONFLICT (day, metric, value) DO UPDATE SET n = n + 1",
  ).bind(day, metric, value).run().catch(() => {});
  context.waitUntil(write);
}

export const country = (request) => request.cf?.country ?? "XX";

/// A person's browser opening a page: browsers send Sec-Fetch-Mode on a click or a typed address,
/// crawlers and link checkers mostly don't, and prefetches say they are one.
export function isPerson(request) {
  const headers = request.headers;
  return request.method === "GET"
    && headers.get("sec-fetch-mode") === "navigate"
    && !headers.has("sec-purpose") && !headers.has("purpose")
    && !bots.test(headers.get("user-agent") ?? "");
}

/// A page opened by a person, not an asset or a crawler.
export function isVisit(request, response) {
  const { pathname } = new URL(request.url);
  // 304: a returning browser revalidating the page, which is still a visit.
  return (response.status === 200 || response.status === 304) && isPerson(request)
    && !/\.[a-z0-9]+$/i.test(pathname.replace(/\.html$/, ""));
}

/// The build of the app making its own update check (URLSession names it "NotchOne/14 CFNetwork/…"),
/// or null for anything else, and for Debug builds, which say so.
export function appBuild(request) {
  if (request.headers.has("x-notchone-debug")) return null;
  return /^NotchOne\/(\d+) CFNetwork\//.exec(request.headers.get("user-agent") ?? "")?.[1] ?? null;
}

export function referrer(request) {
  try {
    const host = new URL(request.headers.get("referer")).hostname.replace(/^www\./, "");
    const own = new URL(request.url).hostname.replace(/^www\./, "");
    return host === own ? null : host.slice(0, 60);
  } catch {
    return "direct";
  }
}

async function sameKey(given, expected) {
  const encode = (text) => crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  const [a, b] = await Promise.all([encode(given), encode(expected)]);
  return crypto.subtle.timingSafeEqual(a, b);
}

export async function isAuthorized(request, env) {
  const given = (request.headers.get("authorization") ?? "").replace(/^Bearer /, "");
  return Boolean(env.STATS_KEY) && Boolean(given) && sameKey(given, env.STATS_KEY);
}

const ranked = (rows, metric) => rows
  .filter((row) => row.metric === metric)
  .reduce((totals, row) => totals.set(row.value, (totals.get(row.value) ?? 0) + row.n), new Map());

const list = (totals) => [...totals]
  .map(([name, n]) => ({ name, n }))
  .sort((a, b) => b.n - a.n)
  .slice(0, 12);

// Counted under these names since 20 December 2026, when bots and Debug builds stopped being counted;
// the old "visit", "download", "check" and "referrer" rows mostly counted crawlers.
const metrics = { visits: "person-visit", downloads: "person-download", installs: "app-check" };

export async function summary(env) {
  const dayList = Array.from({ length: days }, (_, index) =>
    new Date(Date.now() - (days - 1 - index) * 86_400_000).toISOString().slice(0, 10));
  const { results } = await env.DB.prepare("SELECT day, metric, value, n FROM counts WHERE day >= ?")
    .bind(dayList[0]).all();
  const daily = dayList.map((day) => {
    const sum = (metric) => results
      .filter((row) => row.day === day && row.metric === metric)
      .reduce((total, row) => total + row.n, 0);
    return { day, visits: sum(metrics.visits), downloads: sum(metrics.downloads), installs: sum(metrics.installs) };
  });
  const total = (key) => daily.reduce((sum, row) => sum + row[key], 0);
  // The app checks at most once a day, so a day's checks are about that day's Macs running it.
  // Today is still filling up: the last seven whole days, or fewer while counting is new.
  const week = daily.slice(-8, -1).filter((row) => row.day >= countedSince);
  return {
    totals: {
      visits: total("visits"),
      downloads: total("downloads"),
      installs: week.length ? Math.round(week.reduce((sum, row) => sum + row.installs, 0) / week.length) : 0,
    },
    daily,
    visitCountries: list(ranked(results, metrics.visits)),
    downloadCountries: list(ranked(results, metrics.downloads)),
    installCountries: list(ranked(results, metrics.installs)),
    builds: list(ranked(results, "app-build")),
    referrers: list(ranked(results, "person-referrer")),
  };
}

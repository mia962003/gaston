// Unsplash API (https://unsplash.com/documentation). Photos are hotlinked and credited,
// and a download is reported when Mia picks one, as the API guidelines require.

export type Candidate = {
  id: string;
  thumb: string;       // small preview for the review page
  url: string;         // regular size, used in the app
  alt: string;
  creditName: string;
  creditUrl: string;   // photographer profile, with utm parameters
  downloadLocation: string;
};

/** Photos asked for per search. Unsplash counts requests, not photos (50 an hour in demo mode),
 * so one request fetches several screens of the review page. */
export const PER_SEARCH = 30;

/** A failed search, with a message Mia can act on. */
export class PhotoSearchError extends Error {}

const UTM = "utm_source=gaston&utm_medium=referral";

export async function searchPhotos(key: string, query: string, page: number): Promise<Candidate[]> {
  const url = new URL("https://api.unsplash.com/search/photos");
  url.searchParams.set("query", query);
  url.searchParams.set("page", String(page));
  url.searchParams.set("per_page", String(PER_SEARCH));
  url.searchParams.set("orientation", "landscape");
  url.searchParams.set("content_filter", "high");
  const ask = () => fetch(url, { headers: { Authorization: `Client-ID ${key}`, "Accept-Version": "v1" } }).catch(() => null);
  let res = await ask();
  if (!res || res.status >= 500) res = await ask(); // a short outage: one more try
  if (!res || res.status >= 500) throw new PhotoSearchError("Couldn't reach Unsplash. Try again in a minute.");
  if (res.status === 429 || (res.status === 403 && (res.headers.get("x-ratelimit-remaining") === "0" || /rate limit/i.test(await res.text())))) {
    throw new PhotoSearchError("Unsplash's hourly search limit is used up. Try again in up to an hour.");
  }
  if (!res.ok) throw new PhotoSearchError(`Unsplash refused this search (error ${res.status}). Try other words.`);
  const data = (await res.json()) as { results: any[] };
  return data.results.map((p) => ({
    id: p.id,
    thumb: p.urls.small,
    url: p.urls.regular,
    alt: p.alt_description ?? "",
    creditName: p.user?.name ?? "Unknown",
    creditUrl: `${p.user?.links?.html ?? "https://unsplash.com"}?${UTM}`,
    downloadLocation: p.links?.download_location ?? "",
  }));
}

/** Required by the guidelines when a photo is used. */
export async function reportDownload(key: string, downloadLocation: string): Promise<void> {
  if (!downloadLocation) return;
  await fetch(downloadLocation, { headers: { Authorization: `Client-ID ${key}` } }).catch(() => {});
}

export const UNSPLASH_HOME = `https://unsplash.com/?${UTM}`;

/** A zoomed crop shows less of the photo, so ask for a wider file to keep it sharp. */
export function sizedPhoto(photoUrl: string, zoom: number): string {
  if (zoom <= 1) return photoUrl;
  const url = new URL(photoUrl);
  url.searchParams.set("w", String(Math.round(1080 * zoom)));
  return url.toString();
}

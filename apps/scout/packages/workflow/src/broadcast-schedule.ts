import { DEFAULT_ACCOUNT_ID, episodeNumberFromCode, type BroadcastEpisode, type EpisodeState, type AcquisitionSeasonScope, type MediaTitle } from "./domain.js";
import type { WorkflowRepository } from "./repository.js";

export function broadcastScheduleKey(title: Pick<MediaTitle, "tmdbId" | "anilistId">, seasonNumber: number, aniListEntry?: number): string {
  return title.tmdbId === null
    ? `broadcast:anilist:${aniListEntry ?? title.anilistId}`
    : `broadcast:tmdb:${title.tmdbId}:${seasonNumber}`;
}

export async function cacheBroadcastSchedule(repository: WorkflowRepository, accountId: string | undefined,
  title: Pick<MediaTitle, "tmdbId" | "anilistId">, season: Pick<AcquisitionSeasonScope, "seasonNumber" | "metadataOrigin" | "broadcastSchedule">) {
  if (!season.broadcastSchedule || (title.tmdbId === null && !title.anilistId && !season.metadataOrigin)) return;
  const key = broadcastScheduleKey(title, season.seasonNumber, season.metadataOrigin?.anilistId);
  try {
    await repository.setAccountSetting(accountId ?? DEFAULT_ACCOUNT_ID, key, JSON.stringify({ fetchedAt: new Date().toISOString(), episodes: season.broadcastSchedule }));
  } catch (error) {
    console.warn(`[broadcast] could not store ${key}`, error);
  }
}

/** Older season payloads only have dates in the account schedule or episode rows. */
export async function loadAiringSchedule(
  repository: WorkflowRepository, accountId: string | undefined, title: MediaTitle,
  season: Pick<AcquisitionSeasonScope, "seasonNumber" | "metadataOrigin" | "broadcastSchedule">,
  episodes: EpisodeState[] = [],
): Promise<BroadcastEpisode[]> {
  const byNumber = new Map<number, BroadcastEpisode>();
  for (const episode of episodes) {
    if (episode.airDate) {
      const episodeNumber = episodeNumberFromCode(episode.episodeCode);
      byNumber.set(episodeNumber, { episodeNumber, airDate: episode.airDate });
    }
  }
  for (const row of season.broadcastSchedule ?? []) byNumber.set(row.episodeNumber, row);
  try {
    const key = broadcastScheduleKey(title, season.seasonNumber, season.metadataOrigin?.anilistId);
    const raw = await repository.getAccountSetting(accountId ?? DEFAULT_ACCOUNT_ID, key);
    const cached = raw && JSON.parse(raw);
    const rows = Array.isArray(cached) ? cached : cached?.episodes;
    if (Array.isArray(rows)) {
      for (const row of rows) {
        if (Number.isInteger(row?.episodeNumber) && (typeof row.airDate === "string" || typeof row.airingAt === "string")) {
          byNumber.set(row.episodeNumber, row);
        }
      }
    }
  } catch {
    // Cache miss or malformed legacy payload: retain episode dates and the one-episode limit.
  }
  return [...byNumber.values()];
}

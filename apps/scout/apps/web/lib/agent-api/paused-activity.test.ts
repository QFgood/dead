import { NextRequest } from "next/server";
import { beforeEach, expect, it, vi } from "vitest";
import { createEpisodeStates, InMemoryWorkflowRepository } from "@media-track/workflow";
import { GET } from "../../app/api/agent/activity/route";
import { POST as retry } from "../../app/api/agent/library/[id]/retry/route";
import { POST as cancel } from "../../app/api/agent/library/[id]/cancel-acquisition/route";
import { getActivityView } from "../activity-view";
import { getWorkflowRepository } from "../workflow-runtime";

vi.mock("next/server", async load => ({ ...await load<typeof import("next/server")>(), connection: async () => {} }));
vi.mock("./guard", () => ({ agentApiGuard: async () => ({ accountId: "acct_default" }) }));
vi.mock("./owner", () => ({ getOwnerAccountId: vi.fn() }));
vi.mock("../workflow-runtime", () => ({
  getWorkflowRepository: vi.fn(), notificationWindowSince: () => "2026-01-01T00:00:00Z",
  acquireLlmPreflightError: async () => null, cleanupLibraryWork: vi.fn(),
}));

let repository: InMemoryWorkflowRepository;
const scope = { accountId: "acct_default", connectedStorageId: "drive" };
const params = { params: Promise.resolve({ id: "s1" }) };
const request = () => new NextRequest("https://scout.test/api/agent/library/s1", {
  method: "POST", body: JSON.stringify({ storageId: "drive" }),
});

beforeEach(async () => {
  repository = new InMemoryWorkflowRepository();
  vi.mocked(getWorkflowRepository).mockReturnValue(repository);
  await repository.saveWorkflowRunSnapshot({
    ...scope,
    title: { id: "t1", tmdbId: 1, title: "Show", originalTitle: "Show", type: "tv", year: 2025, aliases: [] },
    season: { id: "s1", mediaTitleId: "t1", seasonNumber: 1, status: "active", qualityPreference: "4K",
      storageDirectoryId: "dir", latestAiredSource: "metadata", latestAiredEpisode: 2, totalEpisodes: 3,
      autoAcquirePaused: true, patrolMissSignature: "1,2", patrolMissCount: 2 },
    episodes: createEpisodeStates({ trackedSeasonId: "s1", seasonNumber: 1, latestAiredEpisode: 2, totalEpisodes: 3 }),
    workflowRun: { id: "previous", trackedSeasonId: "s1", kind: "type3_monitor", status: "no_coverage",
      startedAt: "2025-01-01T00:00:00Z", finishedAt: "2025-01-01T00:01:00Z", auditEvents: [] },
    resourceSnapshots: [], decisions: [], transferAttempts: [], notifications: [],
  });
});

it("lists paused seasons on both activity APIs and clears the pause on manual retry", async () => {
  const view = await getActivityView({ repository, ...scope });
  const feed = await (await GET(new NextRequest("https://scout.test/api/agent/activity"))).json();
  expect(feed.paused).toMatchObject([{ mediaTitleId: "t1", trackedSeasonId: "s1", seasonNumber: 1,
    connectedStorageId: "drive", missingEpisodes: [1, 2], message: expect.stringContaining("已暂停自动获取") }]);
  expect(feed.paused).toEqual(view.paused);
  expect((await retry(request(), params)).status).toBe(200);
  expect((await repository.getTrackedSeasonState("s1", scope))?.season).toMatchObject({
    autoAcquirePaused: false, patrolMissCount: 0, patrolMissSignature: null,
  });
  expect(await repository.listActiveWorkflowRuns(scope)).toHaveLength(1);
  expect((await cancel(request(), params)).status).toBe(409);
});

it("cancels tracking without queuing work", async () => {
  expect((await cancel(request(), params)).status).toBe(200);
  expect(await repository.listAllTrackedSeasonStates()).toEqual([]);
  expect(await repository.listActiveWorkflowRuns(scope)).toEqual([]);
});

import { describe, expect, it } from "vitest";
import { isMovieUnreleased } from "../src/index.js";

describe("isMovieUnreleased — the reserve air-time gate", () => {
  const now = "2026-06-15T12:00:00.000Z";

  it("future release date → unreleased (reserve)", () => {
    expect(isMovieUnreleased("2026-12-25", now)).toBe(true);
  });

  it("past release date → released (acquire)", () => {
    expect(isMovieUnreleased("2024-01-01", now)).toBe(false);
  });

  it("today's release date → released (acquire from today)", () => {
    expect(isMovieUnreleased("2026-06-15", now)).toBe(false);
  });

  it("requires explicit release status without a valid date", () => {
    for (const value of [null, undefined, "", "invalid"]) {
      expect(isMovieUnreleased(value, now)).toBe(true);
      expect(isMovieUnreleased(value, now, undefined, "Released")).toBe(false);
    }
  });

  it("compares by calendar date, ignoring time of day", () => {
    // release at 2026-06-16 is still future even though now is late on the 15th
    expect(isMovieUnreleased("2026-06-16", "2026-06-15T23:59:00.000Z")).toBe(true);
  });
});

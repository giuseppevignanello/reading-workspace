import { it, expect } from "vitest";
import { readCheckpoint, savedTheme } from "./devicePreferences";
it("validates corrupt positions, clamps fractions and retains paper as default", () => {
  expect(savedTheme()).toBe("paper");
  window.localStorage.setItem("reading.theme", "unknown");
  expect(savedTheme()).toBe("paper");
  window.localStorage.setItem("position", "invalid");
  expect(readCheckpoint("position")).toBeNull();
  window.localStorage.setItem("position", '{"passage_id":"p1","fraction":99}');
  expect(readCheckpoint("position")).toEqual({ passage_id: "p1", fraction: 1 });
});

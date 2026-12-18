import { File, Paths } from 'expo-file-system';

import { readConfig } from './config';

/** What survives a reload: the cycle count and how many automatic reloads are left. */
export type CycleState = {
  cycle: number;
  remaining: number;
  delayMs: number;
  pendingReload: boolean;
};

const file = new File(Paths.document, 'repro-state.json');

export function readState(): CycleState | undefined {
  if (!file.exists) return undefined;
  try {
    return JSON.parse(file.textSync());
  } catch {
    return undefined;
  }
}

export function writeState(state: CycleState): void {
  file.writeSync(JSON.stringify(state));
}

/**
 * Runs once per React instance. A reload we asked for counts as the next cycle;
 * anything else (a cold start) starts again at cycle 0 with the reloads from the config.
 */
export function startInstance(): CycleState {
  const saved = readState();
  const { restarts, delayMs } = readConfig();
  const state: CycleState = saved?.pendingReload
    ? { ...saved, cycle: saved.cycle + 1, pendingReload: false }
    : { cycle: 0, remaining: restarts, delayMs, pendingReload: false };
  writeState(state);
  return state;
}

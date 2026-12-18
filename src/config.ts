import { File, Paths } from 'expo-file-system';

/**
 * What the next cold start does. Kept in `Documents/repro-config.json` across cold starts.
 * - `none`: Reanimated is never imported.
 * - `reanimated`: `react-native-reanimated` is imported, but nothing animates.
 * - `css`: also renders a view with a Reanimated CSS transition and a CSS animation.
 */
export type Mode = 'none' | 'reanimated' | 'css';

export type Config = {
  mode: Mode;
  /** Reloads to run on their own after a cold start (0: wait for links). */
  restarts: number;
  /** Time between those reloads. */
  delayMs: number;
};

const MODES: readonly Mode[] = ['none', 'reanimated', 'css'];
const DEFAULT_CONFIG: Config = { mode: 'none', restarts: 0, delayMs: 5000 };

const file = new File(Paths.document, 'repro-config.json');

export function readConfig(): Config {
  try {
    if (!file.exists) return DEFAULT_CONFIG;
    const saved = { ...DEFAULT_CONFIG, ...JSON.parse(file.textSync()) };
    return { ...saved, mode: MODES.includes(saved.mode) ? saved.mode : 'none' };
  } catch {
    return DEFAULT_CONFIG;
  }
}

export function writeConfig(config: Partial<Config>): void {
  file.writeSync(JSON.stringify({ ...readConfig(), ...config }));
}

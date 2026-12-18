import { type ComponentType, useEffect } from 'react';
import { Linking, Pressable, StyleSheet, Text, View } from 'react-native';

import { type Mode, readConfig, writeConfig } from './config';
import { startInstance } from './cycle-state';
import { restart } from './restart';

const RUN_RESTARTS = 8;

const config = readConfig();
const state = startInstance();
console.log(`[repro] cycle ${state.cycle}`);

const CssBox: ComponentType | null = config.mode === 'css' ? require('./css-box').CssBox : null;

/**
 * - `reanimatedreload://restart`: reload once.
 * - `reanimatedreload://run?count=8&delayMs=5000`: reload `count` times on its own.
 * - `reanimatedreload://config?mode=none|reanimated|css&restarts=0&delayMs=5000`: what the next cold start does.
 */
function handleUrl(url: string) {
  const [, action = '', query = ''] = /^reanimatedreload:\/\/([a-z]+)\??(.*)$/.exec(url) ?? [];
  const params = Object.fromEntries(query.split('&').map((pair) => pair.split('=')));
  if (action === 'restart') {
    void restart(state, 0);
  } else if (action === 'run') {
    const count = Number(params.count ?? RUN_RESTARTS);
    const delayMs = Number(params.delayMs ?? state.delayMs);
    void restart({ ...state, delayMs }, count - 1);
  } else if (action === 'config') {
    writeConfig({
      ...(params.mode ? { mode: params.mode as Mode } : {}),
      ...(params.restarts ? { restarts: Number(params.restarts) } : {}),
      ...(params.delayMs ? { delayMs: Number(params.delayMs) } : {}),
    });
    console.log(`[repro] next cold start: ${JSON.stringify(readConfig())}`);
  }
}

export function App() {
  const { remaining } = state;

  useEffect(() => {
    const subscription = Linking.addEventListener('url', ({ url }) => handleUrl(url));
    return () => subscription.remove();
  }, []);

  useEffect(() => {
    if (remaining <= 0) {
      if (state.cycle > 0) console.log(`[repro] done after ${state.cycle} reloads`);
      return;
    }
    const timer = setTimeout(() => void restart(state, remaining - 1), state.delayMs);
    return () => clearTimeout(timer);
  }, [remaining]);

  return (
    <View style={styles.screen}>
      <Text style={styles.title}>Reanimated reload</Text>
      <Text style={styles.cycle}>Cycle {state.cycle}</Text>
      <Text style={styles.detail}>Mode: {config.mode}</Text>
      <Text style={styles.detail}>{remaining > 0 ? `${remaining} reloads left` : 'Idle'}</Text>
      {CssBox ? <CssBox /> : null}
      <Pressable style={styles.button} onPress={() => void restart(state, 0)}>
        <Text style={styles.buttonText}>Reload once</Text>
      </Pressable>
      <Pressable style={styles.button} onPress={() => void restart(state, RUN_RESTARTS - 1)}>
        <Text style={styles.buttonText}>Run {RUN_RESTARTS} reloads</Text>
      </Pressable>
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, alignItems: 'center', justifyContent: 'center', gap: 12, padding: 24 },
  title: { fontSize: 16, color: '#555' },
  cycle: { fontSize: 32, fontWeight: '600' },
  detail: { fontSize: 14, color: '#555' },
  button: { backgroundColor: '#222', borderRadius: 8, paddingHorizontal: 16, paddingVertical: 10 },
  buttonText: { color: '#fff', fontSize: 16 },
});

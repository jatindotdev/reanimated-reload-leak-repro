import { registerRootComponent } from 'expo';

import { readConfig } from './src/config';

const { mode } = readConfig();
if (mode !== 'none') {
  require('react-native-reanimated');
}
console.log(`[repro] mode ${mode}`);

registerRootComponent(require('./src/app').App);

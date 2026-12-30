import { TurboModuleRegistry } from 'react-native';

import { timerService } from './solutions/timerService';
import { transistorsoft } from './solutions/transistorsoft';

const isLibraryInstalled = TurboModuleRegistry.get('RNBackgroundGeolocation') !== null;

export const solution = isLibraryInstalled ? transistorsoft : timerService;

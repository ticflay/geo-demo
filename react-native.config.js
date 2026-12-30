const isTimerSolution = process.env.SOLUCAO === 'timer';

module.exports = {
  dependencies: isTimerSolution
    ? { 'react-native-background-geolocation': { platforms: { android: null, ios: null } } }
    : {},
};

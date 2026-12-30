# geo-demo

App de teste para conferir se a captura de localização continua com o app aberto, minimizado e fechado, no Android e no iOS.

- React Native 0.87.1
- [react-native-background-geolocation](https://github.com/transistorsoft/react-native-background-geolocation) 5.10.0, em debug, sem licença

O app pode ser gerado com uma de duas formas de capturar a localização:

- **transistorsoft**, a padrão: usa a biblioteca acima.
- **timer**: um serviço em primeiro plano mantém o app vivo, e um timer em JavaScript captura uma posição por vez e envia de 5 em 5 a um servidor local de teste. Usa `react-native-background-actions` 4.0.1 e `react-native-geolocation-service` 5.3.1. Para gerar, defina `SOLUCAO=timer` antes de compilar. A biblioteca da Transistorsoft fica fora desse app.

As posições ficam salvas no aparelho. A tela mostra em que estado o app estava em cada posição e o maior intervalo sem captura.

## Android

```sh
npm ci
npm run android
```

O app de debug já leva o JavaScript junto, então funciona sem o computador depois de instalado.

1. Toque em **Iniciar rastreio** e permita a localização.
2. Minimize o app e ande por alguns minutos.
3. Feche o app deslizando na lista de recentes e ande por mais alguns minutos.
4. Abra o app e confira a lista.

## Android na nuvem

Em **Actions**, rode **Teste Android**. O fluxo compila o app e testa em três versões do Android ao mesmo tempo. O APK para instalar no celular sai em `geo-demo-apk`.

## iOS sem Mac

Em **Actions**, rode **Teste iOS**. O fluxo compila o app, abre um simulador de iPhone com uma rota simulada e guarda o vídeo, as capturas de tela e os dados em `resultado-ios`.

O simulador comprova o app minimizado. O app fechado pelo usuário precisa de um iPhone de verdade.

## Testes longos

**Teste longo Android** e **Teste longo iOS** repetem o teste em rodadas de até 5 horas, uma depois da outra, até o horário limite informado. No Android, a tela fica apagada e o aparelho fora do carregador. O resultado de cada rodada sai em `longo-<versão>-rodada-<número>`.

```sh
gh workflow run android-longo.yml -f api_level=35 -f until=$(date -d 'tomorrow 09:00' +%s)
gh workflow run ios-longo.yml -f ios=26 -f until=$(date -d 'tomorrow 09:00' +%s)
```

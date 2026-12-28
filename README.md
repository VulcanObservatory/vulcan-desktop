# Vulcão — desktop (Windows, macOS e Linux)

Aplicativo desktop do Observatório do Vulcão em **Tauri v2**: um núcleo Rust
abre [vulcao.org](https://vulcao.org) em janela própria, sem abas e sem barra de
endereço. Links para outros sites abrem no navegador do sistema.

Construído **somente no CI**. O mesmo código gera:

| Sistema | Arquivos |
| --- | --- |
| Windows | `vulcan-windows-setup.exe` (nsis) e `vulcan-windows.msi` |
| macOS | `vulcan-macos.dmg` |
| Linux | `vulcan-linux.AppImage` e `vulcan-linux.deb` |

Os arquivos vão como binários reais (sem zip) para a release `apps` do
repositório principal do Vulcão, junto com Android e iOS.

## Estrutura

```
src-tauri/          núcleo Rust (janela, ícones, alvos de bundle)
ui/                 página de carregamento (frontendDist)
assets/             artefato de origem do ícone
.github/workflows/  CI por sistema + release por tag
```

## Notas

- O app abre o site ao vivo; não há cópia do site empacotada. Atualizou o site,
  atualizou o app.
- macOS sai sem assinatura de desenvolvedor e Windows sem Authenticode: os dois
  pedem confirmação do usuário na primeira abertura (macOS: botão direito →
  Abrir). Notarização e certificado entram quando houver conta paga.
- O `.dmg` do CI é arm64 (runner macOS atual). Intel pode ser adicionado com um
  build universal.

Licença: GNU GPL v3 (veja `LICENSE`).

Repositórios irmãos: [vulcan-android](https://github.com/VulcanObservatory/vulcan-android) ·
[vulcan-ios](https://github.com/VulcanObservatory/vulcan-ios)

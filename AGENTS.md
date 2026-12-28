# AGENTS.md — Vulcão app desktop (Tauri)

## Regra de ouro

**Os apps são construídos e testados SÓ no CI.** Nada de `cargo tauri build` na
máquina de quem edita, nada de bundle commitado. `.github/workflows/ci.yml` é a
única superfície de build, com um job por sistema.

## Por que

O binário que as pessoas baixam é o que o CI gerou. Um bundle local sai com
versão, toolchain e bibliotecas diferentes do publicado.

## Estrutura

- `src-tauri/` — núcleo Rust (Tauri v2). A janela abre `https://vulcao.org`
  diretamente; não há site empacotado dentro do app.
- `src-tauri/tauri.conf.json` — identificador, ícones e alvos de bundle
- `ui/` — página de carregamento usada como `frontendDist` do Tauri
- `.github/workflows/ci.yml` — Linux (AppImage/deb), Windows (nsis/msi), macOS (dmg)
- `.github/workflows/release.yml` — tag `v*` gera release neste repositório

## Convenções

- Rust estável, edição 2021.
- macOS sai sem assinatura de desenvolvedor; Windows sem Authenticode. Os dois
  pedem confirmação do usuário na primeira abertura. Notarização depois.
- Nada de segredo no repositório.

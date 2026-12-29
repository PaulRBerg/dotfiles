#!/usr/bin/env bash
# shellcheck disable=SC2034

BREW_TAPS=(
  bramstein/webfonttools
  etherscan/etherscan-cli
  jackchuka/tap
)

BREW_FORMULAE=(
  # Core utilities
  bash
  bash-completion2
  coreutils
  findutils
  grep

  # Modern CLI tools
  atuin
  bat
  bats-core
  bottom
  difftastic
  dua-cli
  duf
  eza
  fd
  fnm
  fzf
  git-delta
  glow
  gum
  hurl
  hyperfine
  jless
  just
  killport
  lazygit
  lnav
  mprocs
  procs
  ripgrep
  starship
  tealdeer
  television
  tokei
  ugrep
  vivid
  watchexec
  xh
  yazi
  zoxide

  # File and archive utilities
  moreutils
  p7zip
  pigz
  pv
  qpdf
  rename
  tree

  # Development tools
  caddy # local HTTPS reverse proxy for *.localhost (local.caddy in ~/projects/circadian)
  direnv
  etherscan # Etherscan CLI (etherscan/etherscan-cli tap)
  gh
  git
  git-absorb
  git-lfs
  gitleaks
  golangci-lint
  jq
  ls-lint
  lua
  mergiraf
  neovim
  pnpm
  rlwrap
  ruby # gem runtime for run_onchange_setup_ruby_gems.sh
  shellcheck
  shfmt
  sqlite-utils
  taplo
  uv
  vim

  # Image and media
  epubcheck # EPUB validation for the pdf-to-epub skill
  ffmpeg
  gs
  imagemagick # image conversion and covers for the web-to-epub skill
  img2pdf
  llama.cpp # llama-server runtime for marker-pdf's surya OCR models
  lynx
  ocrmypdf
  pandoc # Markdown-to-EPUB builds for the pdf-to-epub skill
  pngquant
  poppler # provides pdftotext
  sfnt2woff
  sfnt2woff-zopfli
  tesseract-lang
  whisper.cpp # whisper-cli for local speech-to-text
  woff2

  # Other utilities
  ack
  cloc
  dutix
  gmp
  gnu-sed
  gnupg
  mac-cleanup-go
  openssh
  pinentry-mac
  screen
  smartmontools
  ssh-copy-id
  tmux
  wget
  yq
  zellij
)

BREW_CASKS=(
  # Browsers
  ungoogled-chromium

  # Quick Look extensions
  qlmarkdown
  syntax-highlight

  # Reading
  calibre # ePUB library server and tools for ~/projects/epubs
)

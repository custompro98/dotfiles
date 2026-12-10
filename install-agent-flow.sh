#!/bin/bash

function print_checking() {
  echo -e "\033[0;31m...checking for $1"
}

function print_installing() {
  echo -e "\033[0;33m...installing $1"
}

function print_updating() {
  echo -e "\033[0;33m...installing $1"
}

function print_installed() {
  echo -e "\033[0;32m... $1 installed"
}

function set_brew_path() {
  BREW_PATH=$(brew --prefix)
}

set_brew_path

## AGENT HARNESSES - OpenCode, Claude

print_checking "opencode"
if ! command -v opencode &> /dev/null
then
  print_installing "opencode"

  brew install opencode
else
  print_updating "opencode"

  brew upgrade opencode
fi


mkdir -p ~/.config/opencode
ln -sFfn ~/.dotfiles/config/opencode/cli.json ~/.config/opencode/cli.json

print_installed "opencode"

print_checking "claude"
if ! command -v claude &> /dev/null
then
  print_installing "claude"

  brew install --cask claude-code
else
  print_updating "claude"

  brew upgrade claude-code
fi

print_installed "claude"

print_checking "pi"
if ! command -v pi &> /dev/null
then
  print_installing "pi"

  curl -fsSL https://pi.dev/install.sh | sh
else
  print_updating "pi"

  pi update
fi

## AGENT MANAGEMENT - herdr

print_checking "herdr"
if ! command -v herdr &> /dev/null
then
  print_installing "herdr"

  brew install herdr
else
  print_updating "herdr"

  brew upgrade herdr
fi

### Integrations

herdr integration install claude
herdr integration install opencode

### Plugins

herdr plugin install kryptamine/herdr-auto-title --yes
herdr plugin install ChmaraX/herdr-nvim --yes
herdr plugin install persiyanov/herdr-reviewr --yes
herdr plugin install jmarbutt/herdr-spaces-pr-status --yes
herdr plugin install jewei/herdr-caffeinated --yes
herdr plugin link ~/.dotfiles/config/herdr/plugins/flow

### Config

mkdir -p ~/.config/herdr
ln -sFfn ~/.dotfiles/config/herdr/config.toml ~/.config/herdr/config.toml

mkdir -p ~/.config/herdr/plugins/config/persiyanov.reviewr
ln -sFfn ~/.dotfiles/config/herdr/plugin-config/persiyanov.reviewr/config.toml ~/.config/herdr/plugins/config/persiyanov.reviewr/config.toml

mkdir -p ~/.config/herdr/plugins/config/jmarbutt.spaces-pr-status
ln -sFfn ~/.dotfiles/config/herdr/plugin-config/jmarbutt.spaces-pr-status/config.json ~/.config/herdr/plugins/config/jmarbutt.spaces-pr-status/config.json

### Skills

npx skills add herdrdev/herdr --skill herdr -g

print_installed "herdr"

## SKILLS

print_checking "skills"

### Third-party (installed into ~/.agents/skills via skills.sh)

npx skills add anthropics/skills --skill skill-creator -g
npx skills add vercel-labs/skills --skill find-skills -g
npx skills add github/gh-stack --skill gh-stack -g
npx skills add mattpocock/skills --skill domain-modeling --skill grill-me --skill grill-with-docs --skill grilling --skill teach -g

### Local (versioned in ~/.dotfiles/agents/skills)

mkdir -p ~/.agents/skills ~/.claude/skills
for skill in ~/.dotfiles/agents/skills/*/; do
  name=$(basename "$skill")
  ln -sFfn "${skill%/}" ~/.agents/skills/"$name"
  ln -sFfn ../../.agents/skills/"$name" ~/.claude/skills/"$name"
done

print_installed "skills"

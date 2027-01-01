### MANAGED BY RANCHER DESKTOP START (DO NOT EDIT)
set --export --prepend PATH "$HOME/.rd/bin"
### MANAGED BY RANCHER DESKTOP END (DO NOT EDIT)

oh-my-posh init fish --config '~/.config/fish/posh-themes/tokyonight_storm.omp.json' | source

set -x EDITOR nvim
set -x GIT_EDITOR nvim

zoxide init fish | source
function j --wraps=zi --description 'alias j=zi'
  zi $argv;
end

# fnm: switch Node per .node-version / .nvmrc
if status is-interactive; and command -q fnm
  fnm env --use-on-cd --shell fish | source
end

### MY FUNCTIONS
# nvim
function nv --wraps=nv --wraps='nvim' --description 'alias nv=nvim'
  nvim $argv; 
end

# lsd
function ll --wraps=ls --wraps='lsd -al' --description 'alias ll=lsd -al'
  lsd -al $argv; 
end

# docker
function dc --wraps=docker-compose --description 'alias dc docker-compose'
  docker compose $argv; 
end

function dcc --wraps='dc -f docker-compose.custom.yml' --description 'alias dcc=dc -f docker-compose.custom.yml'
  dc -f docker-compose.custom.yml $argv; 
end

# git
function gf --wraps='git fetch -p' --description 'alias gf=git fetch -p'
  git fetch -p $argv;
end

function gs --wraps='git switch' --description 'alias gs=git switch'
  if test (count $argv) -eq 0
    git branch --format='%(refname:short)' | fzf | xargs -r git switch
  else
    git switch $argv
  end
end

function pull --description 'alias pull=git pull'
  git pull $argv; 
end

function push --description 'alias push=git push'
  git push $argv; 
end

function stash --description 'alias stash=git stash'
  git stash $argv;
end

function pop --description 'alias pop=git stash pop'
  git stash pop $argv;
end

function glog --description 'alias git log --oneline --decorate --graph --all'
  git log --oneline --decorate --graph --all
end

function cc --wraps=claude --description 'alias cc=claude'
  claude $argv
end

function tmuxpopup -d "toggle tmux popup window"
  set width '90%'
  set height '90%'
  set session (tmux display-message -p -F "#{session_name}")
  set current_dir (basename (tmux display-message -p -F "#{pane_current_path}"))
  set popup_session "popup_$current_dir"
  
  if string match -q "popup_*" $session
    tmux detach-client
  else
    tmux display-popup -d '#{pane_current_path}' -xC -yC -w$width -h$height -E "tmux attach -t $popup_session || tmux new -s $popup_session"
  end
end

function dh --wraps='gh dash -c ~/dotfiles/gh-dash/config.yml' --description 'alias dash=gh dash -c ~/dotfiles/gh-dash/config.yml'
  if command -q gh-dash
    gh-dash -c ~/dotfiles/gh-dash/config.yml $argv
  else
    gh dash -c ~/dotfiles/gh-dash/config.yml $argv
  end
end

function wt-clean --description 'Remove all worktrees except main'
  wt remove -f -y (wt list --format=json | jq -r '.items[] | select(.worktree.main == false) | .branch // .worktree.path')
end

# workmux
function w
  workmux $argv
end

function wd
  w dashboard $argv
end

function ws
  w sidebar $argv
end

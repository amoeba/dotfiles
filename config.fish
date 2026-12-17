set os (uname -s)
set arch (uname -m)

# Keep systemd-based systems awake when logged in via SSH
if status is-interactive; and set -q SSH_CLIENT
    if command -v systemd-inhibit >/dev/null
        if not pgrep -f "systemd-inhibit.*idle" >/dev/null
            echo "Inhibiting sleep via systemd..."
            systemd-inhibit --what=idle:sleep --who="SSH User" --why="Active SSH session" --mode=block fish -l
            exit
        end
    end
end

# brew
if test "$os" = "Darwin"
	if test $arch = "arm64"
	    eval "$(/opt/homebrew/bin/brew shellenv)"
	else if test $arch = "x86_64"
			echo "Initializing Homebrew for Rosetta..."
	    eval "$(/usr/local/bin/brew shellenv)"
	else
	    echo "Architecture unknown, failed to initialize Homebrew."
	end
end

# prompt
set -U pure_symbol_prompt "\$"

### functions
# fzf-git-recent
function fzf-git-recent --description "Switch to branch with fzf"
    set -l result (git recent | fzf | awk '{print $NF}')

    if test -n "$result"
        commandline "git checkout $result"
        commandline -f execute
    else
        echo "Result is empty, skipping checkout"
        commandline -f repaint
    end
end
bind \cb fzf-git-recent

function wt --description "Switch Git worktrees with fzf, or clean up finished ones"
    if test "$argv[1]" = clean
        wt-prs clean $argv[2..-1]
        return
    end
    set -l trees (wt-prs list); or return 1
    test (count $trees) -gt 0; or return 1
    if test (count $trees) -eq 1; and test (git rev-parse --is-bare-repository) = false
        echo 'wt: no other worktrees.' >&2
        return 0
    end
    set -l selected (printf '%s\n' $trees | fzf --ansi --delimiter \t \
        --bind 'start:reload-sync(wt-prs refresh)')
    and pushd (string split -m1 \t -- "$selected")[1]
end
complete -c wt -f -n __fish_use_subcommand -a clean -d "Remove worktrees whose work is merged or pushed"
complete -c wt -f -n "__fish_seen_subcommand_from clean" -s f -l force -d "Remove even if work could be lost"
complete -c wt -f -n "__fish_seen_subcommand_from clean" -s n -l dry-run -d "Show what would be removed"

# fzf-open-editor
function fzf-open-editor --description "Open in $EDITOR with fzf"
	set -l result (fzf)

	if test -n "$result"
		commandline "$EDITOR \"$result\""
		commandline -f execute
	else
		commandline -f repaint
	end
end
bind \co fzf-open-editor

# env vars
set -gx MAKEFLAGS -j8
set -gx EDITOR vim

# paths
fish_add_path "/opt/homebrew/bin"
fish_add_path "$HOME/.cargo/bin"
fish_add_path "$HOME/.local/bin"
fish_add_path "$HOME/go/bin"
fish_add_path "$HOME/.deno/bin"

# aliases
alias R="R --no-save --no-restore-data --quiet"
alias be="bundle exec"
alias k="kubectl"
alias rstudio="open -na Rstudio"
# aliases: git
alias gc="git commit"
alias gs="git status"
alias gap="git add -p"
function pr --description "Check out a PR, or jump to the worktree that already has it" --wraps "gh pr checkout"
    if test (count $argv) -eq 0
        set -l selected (gh pr list --json number,title,headRefName,author \
            --jq '.[] | "\(.number)\t\(.title) [\(.author.login):\(.headRefName)]"' | fzf --delimiter \t)
        test -n "$selected"; or return 1
        set argv (string split -m1 \t -- "$selected")[1]
    end

    set -l info (gh pr view $argv[1] --json headRefName,headRefOid --jq '.headRefName, .headRefOid' 2>/dev/null)
    set -l branch $info[1]
    set -l remote_oid $info[2]
    if test -n "$branch"
        set -l tree (git worktree list --porcelain | awk -v ref="branch refs/heads/$branch" '
            /^worktree / { path = substr($0, 10) }
            $0 == ref    { print path; exit }
        ')
        if test -n "$tree"
            set -l here (git rev-parse --show-toplevel 2>/dev/null)
            if test (realpath "$tree") != (realpath "$here")
                echo "pr: '$branch' is checked out in worktree $tree" >&2
                pushd $tree
                set -l local_oid (git rev-parse "refs/heads/$branch")
                if test "$local_oid" = "$remote_oid"
                    echo "pr: local branch is in sync with GitHub ("(string sub -l 8 $remote_oid)")" >&2
                else if not git cat-file -e "$remote_oid^{commit}" 2>/dev/null
                    echo "pr: GitHub has commits you haven't fetched; run 'gh pr checkout $argv[1]' to update" >&2
                else if git merge-base --is-ancestor $local_oid $remote_oid
                    echo "pr: local branch is behind GitHub; run 'gh pr checkout $argv[1]' to update" >&2
                else if git merge-base --is-ancestor $remote_oid $local_oid
                    echo "pr: local branch is ahead of GitHub (unpushed commits)" >&2
                else
                    echo "pr: local branch has diverged from GitHub" >&2
                end
                return
            end
        end
    end

    gh pr checkout $argv
end
alias sk="skepsis"

# arrow
set -gx ARROW_HOME "$HOME/builds/arrow-$(arch)"
set -gx ARROW_R_DEV "TRUE"
set -gx ADBC_HOME "$HOME/builds/adbc-$(arch)"

# 1p
#source "$HOME/.config/op/plugins.sh"

# atuin
if status is-interactive
	atuin init fish --disable-up-arrow | source
end

# bun
set --export BUN_INSTALL "$HOME/.bun"
set --export PATH $BUN_INSTALL/bin $PATH

# >>> conda initialize >>>
# !! Contents within this block are managed by 'conda init' !!
if test -f /opt/homebrew/Caskroom/miniforge/base/bin/conda
    eval /opt/homebrew/Caskroom/miniforge/base/bin/conda "shell.fish" "hook" $argv | source
else
    if test -f "/opt/homebrew/Caskroom/miniforge/base/etc/fish/conf.d/conda.fish"
        . "/opt/homebrew/Caskroom/miniforge/base/etc/fish/conf.d/conda.fish"
    else
        set -x PATH "/opt/homebrew/Caskroom/miniforge/base/bin" $PATH
    end
end
# <<< conda initialize <<<


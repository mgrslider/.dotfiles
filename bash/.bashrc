# If not running interactively, don't do anything (leave this at the top of this file)
[[ $- != *i* ]] && return

[ -f ~/.dotfiles/bash/.bash_aliases ] && source ~/.dotfiles/bash/.bash_aliases
[ -f ~/.dotfiles/bash/.bash_import ] && source ~/.dotfiles/bash/.bash_import

# Historia
export HISTFILESIZE=10000
export HISTSIZE=10000
export HISTTIMEFORMAT="%F %T "
export HISTCONTROL=erasedups:ignoredups:ignorespace
shopt -s histappend
PROMPT_COMMAND='history -a'

# COMPLETION
if [ -f /usr/share/bash-completion/bash_completion ]; then
    . /usr/share/bash-completion/bash_completion
elif [ -f /etc/bash_completion ]; then
    . /etc/bash_completion
fi

if [[ $- == *i* ]]; then
    bind "set completion-ignore-case on"
    bind "set show-all-if-ambiguous on"
fi

# KOLORY
export CLICOLOR=1
export LS_COLORS='no=00:fi=00:di=00;34:ln=01;36:pi=40;33:so=01;35:do=01;35:bd=40;33;01:cd=40;33;01:or=40;31;01:ex=01;32:*.tar=01;31:*.tgz=01;31:*.zip=01;31:*.gz=01;31:*.bz2=01;31:*.deb=01;31:*.rpm=01;31:*.jpg=01;35:*.jpeg=01;35:*.gif=01;35:*.png=01;35:*.mp3=01;35:*.wav=01;35:'

export LESS_TERMCAP_mb=$'\E[01;31m'
export LESS_TERMCAP_md=$'\E[01;31m'
export LESS_TERMCAP_me=$'\E[0m'
export LESS_TERMCAP_se=$'\E[0m'
export LESS_TERMCAP_so=$'\E[01;44;33m'
export LESS_TERMCAP_ue=$'\E[0m'
export LESS_TERMCAP_us=$'\E[01;32m'

git() {
    if [ "$1" = "am" ]; then
        echo "Komenda 'git am' została zablokowana!"
        return 1
    fi
    command git "$@"
}

update-source() {
    source ~/.bashrc
}

extract() {
    local here=0 tool dir dest base
    local -a archives
    local arg archive

    for arg in "$@"; do
        case $arg in
            -h|--help)
                cat <<'EOF'
extract - rozpakowuje archiwa do folderu o nazwie archiwum (bez rozszerzenia)

użycie: extract [opcje] <plik-archiwum>...

opcje:
    --here       rozpakuj bezpośrednio do bieżącego katalogu (bez tworzenia folderu)
    -h, --help   pokaż tę pomoc

obsługiwane formaty: tar.gz, tar.bz2, tar, tgz, tbz2, zip, rar, 7z, gz, bz2, Z
EOF
                return 0 ;;
            --here) here=1 ;;
            -*)
                echo "nieznana opcja '$arg' (patrz: extract --help)"
                return 1 ;;
            *) archives+=("$arg") ;;
        esac
    done

    for archive in "${archives[@]}"; do
        if [ ! -f "$archive" ]; then
            echo "'$archive' nie jest prawidłowym plikiem!"
            continue
        fi

        case $archive in
            *.tar.gz|*.tgz)   tool=tar; dir=${archive%.tar.gz}; dir=${dir%.tgz} ;;
            *.tar.bz2|*.tbz2) tool=tar; dir=${archive%.tar.bz2}; dir=${dir%.tbz2} ;;
            *.tar)            tool=tar; dir=${archive%.tar} ;;
            *.zip)            tool=zip; dir=${archive%.*} ;;
            *.rar)            tool=rar; dir=${archive%.*} ;;
            *.7z)             tool=7z;  dir=${archive%.*} ;;
            *.gz)             tool=gz;  dir=${archive%.gz} ;;
            *.bz2)            tool=bz2; dir=${archive%.bz2} ;;
            *.Z)              tool=Z;   dir=${archive%.Z} ;;
            *)
                echo "nie wiem jak rozpakować '$archive'..."
                continue ;;
        esac

        if [ "$here" -eq 0 ]; then
            mkdir -p -- "$dir" || continue
            dest="$dir"
        else
            dest="."
        fi

        case $tool in
            tar) tar xvf "$archive" -C "$dest" ;;
            zip) unzip "$archive" -d "$dest" ;;
            rar) rar x "$archive" "$dest/" ;;
            7z)  7z x -o"$dest" "$archive" ;;
            gz)  gunzip -c "$archive" > "$dest/${dir##*/}" ;;
            bz2) bunzip2 -c "$archive" > "$dest/${dir##*/}" ;;
            Z)   uncompress -c "$archive" > "$dest/${dir##*/}" ;;
        esac
    done
}

pac() {
    local pkg
    pkg=$(pacman -Slq | fzf --multi --preview 'pacman -Si {}') || return
    sudo pacman -S --needed $pkg && echo "Zainstalowano $pkg"
}

ypac() {
    local pkg
    pkg=$(yay -Slq | fzf --multi --preview 'yay -Si {}') || return
    yay -S --needed $pkg && echo "Zainstalowano: $pkg"
}


# >>> tmux-manager <
if [[ -x "$HOME/.local/bin/tmux-manager" ]]; then
    tmux-manager auto-resume
    if [[ -z "$TMUX" ]]; then
        if [[ -n "$ZSH_VERSION" ]]; then
            _tmux_manager_fzf() { tmux-manager fzf-dirs-print; zle reset-prompt; }
            zle -N _tmux_manager_fzf
            bindkey '^F' _tmux_manager_fzf
        else
            bind -x '"\C-f": tmux-manager fzf-dirs-print'
        fi
    fi
fi
# <<< tmux-manager <

eval "$(starship init bash)"
# cargo (opcjonalne — plik generowany przez rustup, może nie istnieć)
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"

[[ -o interactive ]] || return

[ -f ~/.dotfiles/bash/.bash_aliases ] && source ~/.dotfiles/bash/.bash_aliases
[ -f ~/.dotfiles/bash/.bash_import ]  && source ~/.dotfiles/bash/.bash_import

HISTFILE=~/.zsh_history
HISTSIZE=10000
SAVEHIST=10000
setopt extended_history          
setopt inc_append_history        
setopt hist_ignore_dups          
setopt hist_ignore_all_dups      
setopt hist_ignore_space         
setopt hist_reduce_blanks
# podgląd z datą: history -i   /   history -i 1

autoload -Uz compinit && compinit
autoload -Uz bashcompinit && bashcompinit   # dla completion pisanych pod bash
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'   # completion-ignore-case
setopt auto_list                                            # show-all-if-ambiguous
unsetopt list_ambiguous
setopt auto_menu

export CLICOLOR=1
export LS_COLORS='no=00:fi=00:di=00;34:ln=01;36:pi=40;33:so=01;35:do=01;35:bd=40;33;01:cd=40;33;01:or=40;31;01:ex=01;32:*.tar=01;31:*.tgz=01;31:*.zip=01;31:*.gz=01;31:*.bz2=01;31:*.deb=01;31:*.rpm=01;31:*.jpg=01;35:*.jpeg=01;35:*.gif=01;35:*.png=01;35:*.mp3=01;35:*.wav=01;35:'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"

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
    source ~/.zshrc
    echo "zsh source files updated"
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
    local out
    local -a pkgs
    out=$(pacman -Slq | fzf --multi --preview 'pacman -Si {}') || return
    pkgs=("${(f)out}")
    (( ${#pkgs} )) || return
    sudo pacman -S --needed "${pkgs[@]}" && echo "Zainstalowano: ${pkgs[*]}"
}

ypac() {
    local out
    local -a pkgs
    out=$(yay -Slq | fzf --multi --preview 'yay -Si {}') || return
    pkgs=("${(f)out}")
    (( ${#pkgs} )) || return
    yay -S --needed "${pkgs[@]}" && echo "Zainstalowano: ${pkgs[*]}"
}

# >>> tmux-manager 
if [[ -x "$HOME/.local/bin/tmux-manager" ]]; then
    tmux-manager auto-resume
    if [[ -z "$TMUX" ]]; then
        _tmux_manager_fzf() {
            tmux-manager fzf-dirs-print
            zle reset-prompt
        }
        zle -N _tmux_manager_fzf
        bindkey '^F' _tmux_manager_fzf
    fi
fi
# <<< tmux-manager 

eval "$(starship init zsh)"

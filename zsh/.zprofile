# ~/.zprofile
# env (m.in. OPENCODE_CLI_CONFIG_CONTENT dla OpenCode) siedzi we wspólnym
# .bash_import — tym samym plikiem co .bashrc/.zshrc; tu tylko startx
[ -f ~/.dotfiles/bash/.bash_import ] && source ~/.dotfiles/bash/.bash_import

if [ -z "$DISPLAY" ] && [ "$XDG_VTNR" = 1 ]; then
    export TERMINAL=ghostty
    exec startx
fi


# Monarch shell defaults. Everything between the markers is managed by Monarch;
# customise aliases outside the markers (or remove the markers to take over).
if [[ $- == *i* ]]; then
    alias cls='clear'
    if command -v eza >/dev/null 2>&1; then
        alias ll='eza -l'
        alias la='eza -la'
        alias ls='eza'
    fi
    alias grep='grep --color=auto'
    PS1='[\u@\h \W]\$ '
fi

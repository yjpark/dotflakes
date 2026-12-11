setenv SSH_ENV $HOME/.ssh/environment

# Not on macOS: there the launchd/Keychain agent is the only agent, and a second
# one here starves a VM's forwarded agent of keys.
if test (uname) != Darwin
    if test -e ~/.ssh/id_ecdsa
        setup-ssh-agent
    else if test -e ~/.ssh/id_ed25519
        setup-ssh-agent
    else if test -e ~/.ssh/id_dsa
        setup-ssh-agent
    else if test -e ~/.ssh/id_rsa
        setup-ssh-agent
    end
end

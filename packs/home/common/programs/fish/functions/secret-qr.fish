# secret-qr — render a secret as a QR code in the terminal so it can be
# scanned into a phone (e.g. moving a SOPS age private key to a password
# manager) without copying it over Slack or the network.
#
# The secret is piped straight to qrencode and rendered in the terminal: it is
# never written to disk, stored in a variable, or passed as a CLI argument
# (which would leak via `ps` and shell history).
#
# Usage:
#   secret-qr FILE            # render the contents of FILE
#   some-cmd | secret-qr      # render stdin
#   secret-qr < FILE          # render stdin from a file
argparse h/help -- $argv; or return

if set -q _flag_help
    echo "Usage: secret-qr [FILE]"
    echo
    echo "Render FILE (or stdin) as a QR code in the terminal for scanning."
    echo "The secret is never written to disk or sent over the network."
    echo
    echo "Examples:"
    echo "  secret-qr ~/.config/sops/age/keys.txt"
    echo "  sops -d secret.age | secret-qr"
    return 0
end

if not command -q qrencode
    echo "secret-qr: qrencode not found on PATH" >&2
    return 1
end

# -m 2 keeps a quiet-zone margin; ansiutf8 gives high-contrast blocks that
# phone cameras scan reliably.
if test (count $argv) -ge 1
    if not test -f "$argv[1]"
        echo "secret-qr: no such file: $argv[1]" >&2
        return 1
    end
    qrencode -r "$argv[1]" -t ansiutf8 -m 2; or return 1
else
    qrencode -t ansiutf8 -m 2; or return 1
end

echo
read -P "Scan the QR code above, then press enter to clear the screen… " -l confirm
clear

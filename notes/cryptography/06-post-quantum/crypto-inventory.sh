#!/usr/bin/env bash
# Quick cryptographic inventory of one Linux host. Read-only.
# Run as root for complete results (sshd -T, private key files).
set -u
echo "# Crypto inventory: $(hostname) $(date -I)"
echo
echo "## Libraries and tools"
printf '%s\n' "- $(openssl version)"
printf '%s\n' "- $(ssh -V 2>&1)"
command -v gpg >/dev/null && printf '%s\n' "- $(gpg --version | head -1)"
echo
echo "## Post-quantum support"
pq_ssh=$(ssh -Q kex | grep -E 'mlkem|sntrup' | paste -sd, -)
echo "- SSH client PQ key exchange: ${pq_ssh:-none}"
pq_tls=$(openssl list -kem-algorithms 2>/dev/null | grep -io 'ml-kem[-0-9]*' | sort -u | paste -sd, -)
echo "- OpenSSL PQ KEMs: ${pq_tls:-none}"
if [ "$(id -u)" -eq 0 ]; then
  echo "- sshd offers: $(sshd -T 2>/dev/null | awk '/^kexalgorithms/{print $2}')"
fi
echo
echo "## SSH host keys"
for f in /etc/ssh/ssh_host_*_key.pub; do
  [ -e "$f" ] && echo "- $(ssh-keygen -lf "$f")"
done
echo
echo "## Certificates outside the system trust store"
find /etc -xdev \( -name '*.crt' -o -name '*.pem' -o -name '*.cer' \) -type f 2>/dev/null \
  | grep -vE '^/etc/ssl/certs/|^/etc/ca-certificates/|/usr/share/ca-certificates' \
  | while read -r c; do
      out=$(openssl x509 -in "$c" -noout -subject -enddate -text 2>/dev/null) || continue
      subj=$(printf '%s\n' "$out" | sed -n 's/^subject=//p' | head -1)
      end=$(printf '%s\n' "$out" | sed -n 's/^notAfter=//p' | head -1)
      alg=$(printf '%s\n' "$out" | awk -F': ' '/Public Key Algorithm/{print $2; exit}')
      bits=$(printf '%s\n' "$out" | grep -oE 'Public-Key: \([0-9]+ bit\)' | grep -oE '[0-9]+' | head -1)
      echo "- $c | $alg ${bits:+$bits-bit} | expires $end | $subj"
    done
echo
echo "## Listening services (check each TLS port with openssl s_client)"
ss -Htln | awk '{print "- " $4}' | sort -u

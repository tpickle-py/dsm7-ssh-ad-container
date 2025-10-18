#!/bin/sh
set -e

echo "Starting SSH Server with DSM PAM Authentication..."

if [ -f /etc/nsswitch-host.conf ]; then
    cp /etc/nsswitch-host.conf /etc/nsswitch.conf
    sed -i 's/syno \[NOTFOUND=return TRYAGAIN=return\] //g' /etc/nsswitch.conf
fi

if [ -d /etc/pam.d-host ]; then
    cp -r /etc/pam.d-host/* /etc/pam.d/ 2>/dev/null || true
    if [ -f /etc/pam.d/sshd ]; then
        sed -i '/^auth/d' /etc/pam.d/sshd
        sed -i '/^account/d' /etc/pam.d/sshd
        sed -i '/^password/d' /etc/pam.d/sshd
        sed -i '/^session/d' /etc/pam.d/sshd
        sed -i '/pam_syno/d' /etc/pam.d/sshd
        
        cat > /etc/pam.d/sshd <<PAMCONF
# Authentication
auth        sufficient    pam_winbind.so
auth        sufficient    pam_unix.so nullok
# Account management
account     sufficient    pam_winbind.so
account     sufficient    pam_unix.so
# Password management
password    sufficient    pam_winbind.so
password    sufficient    pam_unix.so
# Session management
session     required      pam_mkhomedir.so skel=/etc/skel umask=0077
session     optional      pam_winbind.so
session     optional      pam_unix.so
session     optional      pam_lastlog.so
PAMCONF
    fi
fi

cat > /etc/ld.so.conf.d/dsm-samba.conf <<LDCONF
/opt/dsm-samba/lib
/opt/dsm-samba/lib/samba
LDCONF
ldconfig 2>/dev/null

mkdir -p /usr/local/lib/dsm-winbind
cp /opt/dsm-usr/lib/libnss_winbind.so.2 /usr/local/lib/dsm-winbind/ 2>/dev/null || true
cp /opt/dsm-usr/lib/libwbclient.so.0 /usr/local/lib/dsm-winbind/ 2>/dev/null || true
cp /opt/dsm-usr/lib/security/pam_winbind.so /usr/lib/x86_64-linux-gnu/security/ 2>/dev/null || true
ln -sf /usr/local/lib/dsm-winbind/libnss_winbind.so.2 /usr/lib/x86_64-linux-gnu/libnss_winbind.so.2 2>/dev/null || true
echo "/usr/local/lib/dsm-winbind" > /etc/ld.so.conf.d/dsm-winbind.conf
ldconfig 2>/dev/null

if [ ! -f /etc/ssh/ssh_host_rsa_key ]; then
    ssh-keygen -A
fi
chmod 600 /etc/ssh/ssh_host_*_key 2>/dev/null || true
chmod 644 /etc/ssh/ssh_host_*_key.pub 2>/dev/null || true

touch /var/log/lastlog
chmod 644 /var/log/lastlog

mkdir -p /data/homes
chmod 755 /data/homes

echo "Pre-creating home directories and fixing shells for AD users..."
echo "Using domain: ${AD_DOMAIN} (${AD_DOMAIN_FQDN})"

# Process all AD users - both DOMAIN\user and user@domain.local formats
getent passwd | grep -E "@|\\\\|${AD_DOMAIN}" | awk -F: -v domain="$AD_DOMAIN" -v fqdn="$AD_DOMAIN_FQDN" '
{
    user = $1
    uid = $3
    gid = $4
    gecos = $5
    
    # Extract shortname - remove domain prefix and suffix
    shortname = user
    gsub(/.*\\/, "", shortname)
    gsub(/@.*/, "", shortname)
    
    real_home = "/data/homes/" shortname
    
    print "Setting up user:", user, "->", real_home > "/dev/stderr"
    
    # Create home directory
    system("mkdir -p \"" real_home "\"")
    system("chown " uid ":" gid " \"" real_home "\" 2>/dev/null || chown \"" user "\" \"" real_home "\" 2>/dev/null || true")
    system("chmod 700 \"" real_home "\"")
    
    # Output new passwd line with bash shell
    print user ":x:" uid ":" gid ":" gecos ":" real_home ":/bin/bash"
    
    # Handle old AD home symlink
    ad_home = $6
    if (ad_home != "" && ad_home != real_home) {
        system("mkdir -p \"$(dirname \"" ad_home "\")\" 2>/dev/null || true")
        system("ln -sf \"" real_home "\" \"" ad_home "\" 2>/dev/null || true")
    }
}
' >> /etc/passwd

# Also add user@domain format for each DOMAIN\user entry
echo "Adding alternative user@${AD_DOMAIN_FQDN} format entries..."
grep "${AD_DOMAIN}\\\\" /etc/passwd | awk -F: -v fqdn="$AD_DOMAIN_FQDN" '
{
    # Extract username from DOMAIN\user
    full = $1
    gsub(/.*\\/, "", full)
    
    # Create user@domain.local format
    alt_user = full "@" fqdn
    
    print "Adding alternative format:", alt_user > "/dev/stderr"
    
    # Output same entry but with user@domain.local format
    print alt_user ":x:" $3 ":" $4 ":" $5 ":" $6 ":" $7
}
' >> /etc/passwd

# Make nsswitch check files (our /etc/passwd) before winbind
sed -i 's/^passwd:.*/passwd: files winbind/' /etc/nsswitch.conf

echo "✓ Home directories and shells configured"

echo "Sample passwd entries (both formats):"
grep -E "${AD_TEST_USER}|${AD_DOMAIN}" /etc/passwd 2>/dev/null | head -5 || echo "No entries found"

echo "Starting OpenSSH server..."
exec "$@"

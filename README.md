# DSM7 SSH Server with Active Directory Authentication

A Docker container that provides SSH access on a custom port (2222) using Synology DSM7's built-in Active Directory authentication via PAM/Winbind.

## Features

- ✅ Authenticate with AD credentials (both `DOMAIN\user` and `user@domain.local` formats)
- ✅ Custom SSH port (2222) to avoid conflicts with DSM's SSH
- ✅ Uses DSM's existing AD/Samba integration
- ✅ Persistent home directories
- ✅ No password storage in container

## Prerequisites

- Synology NAS running DSM 7.x
- NAS already joined to Active Directory domain
- Docker installed on your NAS

## Quick Start

1. Clone this repository to your NAS:
```bash
cd /volume1/docker
git clone https://github.com/tpickle-py/dsm7-ssh-ad-container.git
cd dsm7-ssh-ad-container
```

2. Edit `docker-compose.yml` and set your domain:
```yaml
environment:
  - AD_DOMAIN=YOURDOMAIN        # NetBIOS name
  - AD_DOMAIN_FQDN=yourdomain.local  # Full domain name
```


3. Create required directories:
```bash
mkdir -p ssh logs
```

4. Build and start:
```bash
docker-compose up -d
```

5. Connect:
```bash
ssh -p 2222 'DOMAIN\username'@your-nas.local
# or
ssh -p 2222 username@domain.local@your-nas.local
```

## Configuration

### Environment Variables

- `TZ` - Timezone (default: America/New_York)
- `AD_DOMAIN` - Your Active Directory NetBIOS domain name
- `AD_DOMAIN_FQDN` - Your Active Directory fully qualified domain name
- `AD_TEST_USER` - Username for testing (optional)

### Volumes

- `/volume1/homes` - Maps to container's `/data/homes` for user home directories
- `./ssh` - SSH host keys and configuration
- `./logs` - Container logs

### Ports

- `2222` - SSH port (configurable in `ssh/sshd_config`)

## Troubleshooting

### Authentication fails
```bash
# Check if users are visible
docker exec ssh-pam-server getent passwd | grep YOURDOMAIN

# Check logs
docker logs ssh-pam-server
```

### Connection closes immediately
Check that users have valid shells in the container's `/etc/passwd`.

### Can't connect to port 2222
Ensure the port isn't blocked by DSM firewall or already in use.

## How It Works

1. Container mounts DSM's Samba/Winbind libraries and configuration
2. Entrypoint script creates `/etc/passwd` entries for AD users with `/bin/bash`
3. PAM authenticates against DSM's Winbind
4. Home directories are created in `/data/homes/<username>`


## Security Notes

- Container runs with `no-new-privileges` security option
- No passwords stored in container
- Authentication handled by DSM's existing AD integration
- Uses read-only mounts for system components


## Contributing

Pull requests welcome! Please test thoroughly before submitting.


## License

MIT License - feel free to use and modify

## Credits

Created to solve the issue of DSM7's limited SSH port customization while maintaining AD authentication.
```


## Adding Additional Mounts

By default, only user home directories (`/volume1/homes`) are mounted. To give SSH users access to other directories:

1. Edit `docker-compose.yml` and add volumes under the `volumes:` section:
```yaml
volumes:
  # Existing mounts (required)
  - /etc/pam.d:/etc/pam.d-host:ro
  - /etc/nsswitch.conf:/etc/nsswitch-host.conf:ro
  # ... other system mounts ...

  # User data (required)
  - /volume1/homes:/data/homes:rw

  # Your custom mounts (add as needed)
  - /volume1/ProjectFiles:/mnt/projects:rw
  - /volume1/CompanyData:/mnt/data:ro
```

2. Restart the container:
```bash
docker-compose down && docker-compose up -d
```

3. SSH users can now access these directories:
```bash
ssh -p 2222 user@domain@nas.local
cd /mnt/projects
ls -la
```

### Common Mount Examples

| Host Path | Container Path | Use Case | Permissions |
|-----------|----------------|----------|-------------|
| `/volume1/shared` | `/mnt/shared` | Team shared files | `:rw` |
| `/volume1/docker` | `/mnt/docker` | View Docker configs | `:ro` |
| `/volume1/media` | `/mnt/media` | Media management | `:rw` |
| `/volume1/backups` | `/mnt/backups` | Access backups | `:ro` |
| `/volume1/web` | `/var/www` | Web development | `:rw` |

### Security Considerations

- Use `:ro` (read-only) for sensitive directories
- Avoid mounting system directories (`/etc`, `/bin`, `/usr`) unless necessary
- Consider file permissions - users need appropriate UID/GID permissions on the host
- Test access with `ls -la` after mounting to verify permissions


# Git Multi Account Templates

A curated collection of scripts and configurations for managing multiple Git accounts seamlessly on a single machine.

## Tools

- **[git-multi-account-templates](./git-multi-account-templates/README.md)**: Templates and configuration patterns for managing multiple Git accounts seamlessly on one machine.

## Contributing

See [CONTRIBUTING.md](./CONTRIBUTING.md) for how to add a new tool or improve an existing one.

## License

[MIT](./LICENSE)

## Quick Start

```bash
curl -fsSL https://raw.githubusercontent.com/Aakhroot/02d/main/git-multi-account-templates/setup-git-accounts.sh | bash -s --
```

## Example - without account.conf file

```bash

git-multi-account-templates$ ./setup-git-accounts.sh
=== Multi-Account GitHub Setup ===
Base directory for repos [~/dev]: 

----------------------------------------
Account label (e.g. personal, work): personal
Git user.name for 'personal': personal
Git user.email for 'personal': 311111170+personal@users.noreply.github.com
Repo directory for 'personal' [~/dev/personal/]: 
SSH key path for 'personal' [~/.ssh/id_ed25519_personal]: 
Updated /home/dev/.gitconfig-personal
Added includeIf rule for ~/dev/personal/ to /home/dev/.gitconfig
Generate new ed25519 SSH key at ~/.ssh/id_ed25519_personal? [Y/n]: y
Generating public/private ed25519 key pair.
Enter passphrase for "/home/dev/.ssh/id_ed25519_personal" (empty for no passphrase): 
Enter same passphrase again: 
Your identification has been saved in /home/dev/.ssh/id_ed25519_personal
Your public key has been saved in /home/dev/.ssh/id_ed25519_personal.pub
The key fingerprint is:
SHA256:NKLDJLKJFLKDNLFjkdjkfdfksdfsdjflskdnfsldkfjskdfj/FY 43434343470+personal@users.noreply.github.com
The key's randomart image is:
+--[ED25519 256]--+
|     ..........  |
|   +++++++++++   |
|   +++++++++++   |
|   +++++++++++   |
|   +++++++++++   |
+----[SHA256]-----+

Public key for 'personal' GitHub account
(GitHub -> Settings -> SSH and GPG keys -> New SSH key):

ssh-ed25519 NKLDJLKJFLKDNLFjkdjkfdfksdfsdjflskdnfsldkfjskdfj/bVkOug2n 43434343470+personal@users.noreply.github.com

Press Enter after adding the public key to GitHub (or Ctrl+C to stop)... 

Clone a repo into /home/dev/dev/personal/? [y/N]: n
Add another GitHub account? [y/N]: n

========================================
               SUMMARY                  
========================================
ACCOUNT        REPO DIR               SSH KEY                      EMAIL
-------        --------               -------                      -----
personal        ~/dev/personal/         ~/.ssh/id_ed25519_personal    43434343470+personal@users.noreply.github.com
========================================



```

## Testing - Verify SSH Keys
```bash
git-multi-account-templates$ ./setup-git-accounts.sh --test
=== Testing GitHub SSH Connections ===
Testing GitHub SSH auth for 'personal'...
  Hi personal! You've successfully authenticated, but GitHub does not provide shell access.
[personal] OK
Testing GitHub SSH auth for 'Work'...
  Hi Work! You've successfully authenticated, but GitHub does not provide shell access.
[Work] OK
Testing GitHub SSH auth for 'school'...
  Hi school! You've successfully authenticated, but GitHub does not provide shell access.
[school] OK

Tested: 3 | Passed: 3 | Failed: 0
```






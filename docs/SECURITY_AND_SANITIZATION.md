# Security and Sanitization

This repo is public. Only sanitized guides belong here.

## Allowed

- device-generic technical documentation
- reproducible commands with placeholders
- sanitized bug/fix notes
- partition names, prop keys, generic Android paths (`/data/media/0`, `/dev/block/by-name/...`)
- checksums for release artifacts published intentionally

## Never commit

- tokens, passwords, cookies, private keys, OAuth secrets
- personal emails, phone numbers, IMEIs, serial numbers, MAC addresses
- LAN/WAN IPs, hostnames tied to a person
- local absolute host paths (`/home/...`, `/data/user/0/...`, `/storage/emulated/0/...` from a personal machine)
- adb device serials or `adb -s <personal-ip>` examples
- chat logs, session exports, private archives, screenshots with personal data
- proprietary ROM dumps / firmware blobs not cleared for redistribution
- full `getprop`/`logcat` dumps unless scrubbed

## Before commit/push

```sh
git grep -nE 'gho_|ghp_|AKIA|BEGIN .*PRIVATE KEY|@gmail\.com|@users\.noreply|/data/user/0/|/storage/emulated/0|192\.168\.|10\.[0-9]+\.[0-9]+\.[0-9]+|adb -s [0-9]' -- .
```

Review hits manually. Sample hook patterns can false-positive; confirm context.

## Reporting issues

Use [`templates/bug-report.md`](../templates/bug-report.md). Redact identifiers and personal data before posting logs.

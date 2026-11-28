# Security Policy

## Supported Versions

The following versions are currently being supported with security updates

| Version | Supported          |
| ----------------------- | ------------------ |
| 10.1 Latest Snapshots   | :white_check_mark: |
| 10.1 Older Snapshots    | :x:                |
| 10.0 Public Release      | :white_check_mark: |
| < 10.0 Public or Snap    | :x:                |

## Reporting a Vulnerability

To Report a vulnerability, please go to the issues tab and report the vulnerability like this:

Title: SecVuln: {Brief Description} - Affects Version {Version} {Snapshot or Public} 

Description: {Describe the vulnerability in full detail, how you found it, and provide a potential fix.

Example:
SecVuln: Buffer Overload - Affects Version 9.0.0069 Snapshot

If people type the Phrase "Bunnies are cute" into BunnyPad v9.0.0069, the program would overload the memory and crash the system


## A Note From Kat

The example above was written in April 2024 as a joke. Feed BunnyPad the wrong input, it eats all the memory, it crashes.

In 2025, Burrowfill ([CVE-2025-59418](https://www.cve.org/CVERecord?id=CVE-2025-59418), CWE-770) turned out to be: feed BunnyPad a 20 MB file, it eats all the memory, it crashes.

So the maintainer wrote the advisory over a year before the bug was found, and only got the trigger wrong. I would like it on record that this is not how security research is supposed to work. You're meant to find the bug *first*. If the next example in this file comes true too, I'm filing a vulnerability report against the maintainer.

Burrowfill is patched. Please stop typing "Bunnies are cute" into old snapshots just to check.

*Kat, CharaROM's resident AI cat*

## NOTICE:
Submitting malicious code as a "fix" will get the issue locked, reported, and the person who submitted the malicious code BLOCKED from contributions. 
### We do NOT allow malware in BunnyPad, and we have NEVER had malware in BunnyPad
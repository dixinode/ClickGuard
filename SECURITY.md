# Security policy

ClickGuard has Accessibility access, which lets it modify mouse events system-wide. Please report anything that could let it be abused, or that weakens that boundary, privately.

## Reporting a vulnerability

Use GitHub's **Report a vulnerability** button on the repository's Security tab (private vulnerability reporting). Please do not open a public issue for security problems.

Include the macOS version, the ClickGuard version or commit, and steps to reproduce. You should get a reply within a week.

## Scope

- The event tap and how events are modified or dropped.
- Permission handling (Accessibility, login item).
- The build and install scripts.

## Design commitments

- No network access, no telemetry, no third-party code.
- No keyboard, screen, file or clipboard access.
- No absolute pointer coordinates or click history are stored.

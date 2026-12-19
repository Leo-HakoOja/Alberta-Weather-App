# decision-01: Google Play Console developer fee

## Decision

Pay the one-time US$25 Google Play Console registration and open a personal
developer account for Alberta Weather.

## Date

2026-12-19

## Context

Android distribution to the operator's father (approval gate: paid service,
account setup). Free alternatives were compared in
[ADR 0012](../adr/0012-android-play-internal-testing.md).

## Options considered

1. **Play Console, internal testing:** US$25 once (about CA$37).
2. **Firebase App Distribution:** free, sideloaded, manual updates.
3. **GitHub Releases plus Obtainium:** free, sideloaded, public APK.

## Chosen option

Option 1.

## Reason

Operator, 2026-12-19: "I had to pay, I think, $100 to be an Apple developer,
so paying $35 or $40 to be a Android developer isn't the end of the world
either."

## Tradeoffs

A cash cost where the free options cost nothing; a second vendor account
(Google) holding identity documents.

## Risks

Identity verification can take days. Play policy changes can add steps
before production (the 12-tester closed test already does).

## Follow-up

- Operator creates the account himself (authentication).
- Reversal: the fee is not refundable; the account can be closed.

# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Status

Greenfield project: the repo is empty and has no code, build tooling or git history yet. Everything below is the agreed plan, not a description of existing code. Update this file as the project takes shape.

## Purpose

A simple gym maintenance app for small gym owners. It exists because gyms lose money when members pay part of a fee, promise to pay the rest later, and both sides forget. The goal is recognition and a small paid pilot, not large revenue.

MVP features:
- Members and membership plans
- Payments with partial payments; dues = plan price minus payments made
- Due reminders
- Revenue reports
- Machine maintenance and inventory (a simple list with service dates)

## Relationship to the Apoorva app

- Apoorva is a separate offline-first POS app in `../apoorva-skip-2`. Its `Apoorva*` packages (org/tenant, storage) are tied to its own models, so this project must not depend on them.
- Copy its patterns, not its code: SwiftPM packages in layers, a composition root with no singletons, protocol-based DAOs, and a repository layer.
- Reusable remote libraries (hosted on git, pinned by version): `ManiSwiftUIComponents` for UI and `ManiLogger` for logging.

## Planned architecture

- Swift and SwiftUI, built with Skip for iOS and Android, as in Apoorva.
- Offline-first like Apoorva: local SQLite via `skip-sql` is the source of truth and syncs to Firestore, so every staff phone sees the same gym data.
- Organization and user management mirror Apoorva: `users/{uid}` with `assignedOrgs`/`selectedOrganization`, `organizations/{orgId}` path tenancy, and email invites at `invites/{orgId}_{email}`. See `docs/08-firestore-and-rules.md`.
- Staff and roles are in scope. Staff log in with their own accounts (Firebase Auth); there is no PIN switching on a shared device. Owners configure per-role permissions. See `docs/07-data-model.md`.
- Firebase is used from the start for Auth, feature flags (Remote Config), Analytics and crash reporting. Firestore sync is in v1 (decided). Security rules must enforce each role's permissions per org, not just the UI. Everything is scoped by `orgId`. Follow the pattern of Apoorva's `ApoorvaFeatureFlags` and `ApoorvaServices/Observability`, but write gym-specific copies.
- Uses its own new Firebase project, separate from Apoorva's. Do not reuse Apoorva's `GoogleService-Info.plist` or `google-services.json`.
- Planned packages: `GymModels`, `GymStorage`, `GymRepository`, `GymModules`, `GymAppCore`.
- Put an `orgId` on every record from the start, so multi-gym support and later sync don't need a migration.
- Reminders start as local notifications plus a share-to-WhatsApp link. Server push comes later.
- Data must be exportable, such as member and payment lists.

## Working rules (user preference)

- Do not run `scripts/build.sh` after code changes. Run it only when the user asks.

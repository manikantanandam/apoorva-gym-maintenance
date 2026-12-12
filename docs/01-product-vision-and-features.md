# Product vision and features

## Problem

Small gyms lose money when a member pays part of a fee, promises to pay the rest later, and both the member and the gym forget. The idea came from a conversation with a gym trainer. Owners have no simple record of who owes what.

## Vision

A simple gym management app for small gym owners, sold later as a monthly subscription. The first goal is recognition and a small paid pilot with one real gym, not large revenue.

## Personas

| Persona | Needs |
|---|---|
| Owner | See dues, revenue and staff activity. Configure what each role can do. |
| Manager / front desk | Add members, record payments, send reminders. |
| Trainer | See assigned personal-training clients and sessions. |

## Modules

| Module | MVP | Later |
|---|---|---|
| Members and plans | Yes | Attendance, photos |
| Memberships and payments (partial payments, dues) | Yes | Online payments |
| Due reminders | Local notifications and WhatsApp share | Server push |
| Revenue reports | Yes | Exports, charts per trainer |
| Machines and service log | Simple list with service dates | Vendor tracking, cost reports |
| Staff and roles | Yes (owner-configured permissions) | Per-staff overrides |
| Personal training | Packages, enrollments, sessions | Trainer commission reports |
| Auth and organizations | Email and password, email invites | Phone OTP (needs Blaze plan) |

## Differentiator

Dues come first. The balance is derived from price minus payments, and reminders use a promised-payment date, so a half payment can't be forgotten.

## Non-goals for v1

- Online payment collection
- Member-facing app
- Multi-branch reporting

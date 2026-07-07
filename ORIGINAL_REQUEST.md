# Original User Request

## Initial Request — 2026-07-05T17:36:47+05:30

# Teamwork Project Prompt — Draft

> Status: Launched
> Goal: Craft prompt → get user approval → delegate to teamwork_preview

An autonomous multi-agent system that researches, identifies, and executes online tasks or jobs that require zero human intervention, starting with no initial budget and strictly complying with platform Terms of Service.

Working directory: ~/teamwork_projects/autonomous_earner
Integrity mode: development

## Requirements

### R1. Research & Identification
The system must autonomously research and identify legitimate, ToS-compliant online tasks or jobs that can be fully automated without any initial capital.

### R2. Automation Pipeline
The system must develop a fully automated script (e.g., Python) capable of executing the identified tasks without any human intervention.

### R3. Dry-Run Reporting
The system must operate in a 'dry-run' mode, simulating the execution of the identified tasks. It must generate a detailed report of potential earnings, proving feasibility and projecting an earning rate of at least $1 per hour.

## Acceptance Criteria

### Research
- [ ] A generated report (`earnings_report.md`) exists listing at least one viable earning method, detailing the platform, ToS compliance verification, and projected hourly earning rate.

### Automation
- [ ] An automation script (e.g., `dry_run_bot.py`) exists that performs a dry-run of the earning method (e.g., successfully fetching available tasks or simulating completion) without taking irreversible actions.
- [ ] The script executes without errors and requires zero interactive user input.

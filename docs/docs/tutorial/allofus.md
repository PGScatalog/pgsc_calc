---
sidebar_label: All of Us deployment
description: Calculate scores on one All of Us VM with Conda
---

# Calculate scores in All of Us with Conda

Use [Calculate scores in All of Us with Conda](../howto/single-vm-conda.md)
for the alpha.2 instructions. The guide covers the environment, inputs, resource
settings, calculation, results and resume.

You need genotype and scoring files that your workspace VM can read.
Use [Workbench's read-only mount for genotype inputs](../howto/single-vm-conda.md#use-mounted-genotype-files-in-workbench) to read them without copying them to the VM in advance.
Use the [official All of Us Conda instructions](https://support.researchallofus.org/hc/en-us/articles/31335822037524-How-to-use-Anaconda-in-the-Researcher-Workbench)
if Conda is unavailable in your terminal.

The calculation uses one VM. It does not require Google Batch or Docker.

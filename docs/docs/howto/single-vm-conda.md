# Calculate scores in All of Us with Conda

Run pgsc_calc alpha.2 from your All of Us workspace terminal.
The calculation runs on one VM.
You do not need Google Batch or Docker for this route.
Validation in All of Us is still pending.

You need the alpha.2 files that contain `scripts/setup-conda.sh`.
Prepare your genotype and scoring files before you start the calculation.
Use file paths that your VM can read.

## 1. Open your workspace terminal

Open a terminal in the pgsc_calc folder.
Check that the setup file and Conda are available:

```bash
test -f scripts/setup-conda.sh
conda --version
```

If the file check fails, obtain the alpha.2 candidate that includes the Conda setup.
If Conda is unavailable, follow the [All of Us Conda instructions](https://support.researchallofus.org/hc/en-us/articles/31335822037524-How-to-use-Anaconda-in-the-Researcher-Workbench).
Do not replace the workspace's Conda installation.

Choose a folder where you can write files.
Allow space for the environment, input files, temporary files and results.
Replace `/path/to/your/analysis` below with that folder.
Run the remaining commands in the same terminal.

```bash
PGSC_REPO="$PWD"
PGSC_WORK=/path/to/your/analysis
PGSC_ENV="$PGSC_WORK/pgsc_calc-alpha2-env"
PGSC_RUN="$PGSC_WORK/run"
export NXF_HOME="$PGSC_WORK/nextflow"
mkdir -p "$PGSC_RUN" "$NXF_HOME"
```

## 2. Prepare the environment once

Keep internet access available during setup.
The Conda channels are `conda-forge` and `bioconda`, with `nodefaults` and strict priority.
It also installs the required Python code and locked Python dependencies.

```bash
bash "$PGSC_REPO/scripts/setup-conda.sh" "$PGSC_ENV"
```

Wait for `Runtime ready` before you continue.
If setup reports an error, stop and keep the error message.
Correct the cause before you retry with a new environment path.
The setup does not replace an existing environment.

Activate the environment:

```bash
source "$(conda info --base)/etc/profile.d/conda.sh"
conda activate "$PGSC_ENV"
```

Keep this environment in the same folder.
Nextflow will use it for every calculation step.

## 3. Prepare the input files

Create a samplesheet with one row for each genotype file.
Use the same sampleset name for files from the same callset.
Run separate callsets in separate analyses.

For BGEN input, use these columns:

```csv
sampleset,chrom,path,file_format,genotyping_method,bgen_sample_file
cohort,1,/path/to/data/chr1.bgen,bgen,wgs,/path/to/data/cohort.sample
```

Replace the example paths with your VM paths.
Add the other files and chromosomes that your scores need.
Keep each `.bgen.bgi` index beside its BGEN file.
Use `wgs` for sequencing data or `array` for genotyping-array data.
See the [input instructions](../../../README.md#1-prepare-your-files) for VCF files and other input requirements.
The README's `/input/...` Docker paths are examples, not paths on your workspace VM.

Create the input folders if they do not exist:

```bash
mkdir -p "$PGSC_WORK/input/scores"
```

Save the samplesheet as `$PGSC_WORK/input/samplesheet.csv`.
Place your scoring files in `$PGSC_WORK/input/scores/` or change the calculation command to their location.
Use scoring files for the same genome build as your genotypes.

For this route, make data available as files before starting pgsc_calc.
Do not put `gs://` URLs in the example samplesheet.
Use your workspace's data-access instructions to obtain the correct local paths.
This guide does not provide a cohort download or cloud-storage mounting procedure.

If a scoring file contains X or Y variants, prepare a sex map.
Use a tab-separated file with `sample_id` and `sex` headers.
Use `0` for unknown, `1` for male and `2` for female.
Include every genotyped sample.

## 4. Set the CPU and memory allocations

Copy the example configuration before your first run:

```bash
cp "$PGSC_REPO/conf/single-vm.config" "$PGSC_RUN/vm.config"
```

Edit `$PGSC_RUN/vm.config` to match your VM.
The example sets a total task budget of 14 CPUs and 90 GB.
Reduce these values if your VM has fewer resources.
Leave capacity for Nextflow and the operating system.

Nextflow uses these values to schedule calculation steps.
They do not impose a hard limit on actual memory use.

## 5. Run the calculation

Set `--target_build` to match your data.
The example uses GRCh38 and a minimum matched-variant proportion of 0.75.
Change the paths if you saved your inputs elsewhere.

```bash
cd "$PGSC_RUN"
nextflow run "$PGSC_REPO/main.nf" -profile conda \
  --conda_env "$PGSC_ENV" \
  -c "$PGSC_RUN/vm.config" \
  --input "$PGSC_WORK/input/samplesheet.csv" \
  --scorefile "$PGSC_WORK/input/scores/*.txt.gz" \
  --target_build GRCh38 --min_overlap 0.75 \
  --outdir "$PGSC_WORK/results"
```

If your scores contain X or Y variants, add `--sex_map /path/to/sex.tsv` to this command.
Do not add the `gcb` or `offline` profile.
Do not add `--run_ancestry`. Alpha.2 does not support ancestry adjustment.

Wait for Nextflow to report that the pipeline completed successfully.
If it reports an error, keep the log and correct the reported problem.
Do not treat files from a failed run as complete results.

## 6. Check and save the results

Open `$PGSC_WORK/results/report.html`.
Review the matching summary before you use the calculated scores.
Check that the expected scores and samples appear in `scores.txt.gz`.

Save the results to your workspace storage using the platform's file-storage procedure.
Before deleting or replacing the VM, also save the files needed for resume.
Do not assume that deleting a VM preserves its local files.

## Resume an interrupted calculation

Keep the environment and these folders at their existing paths:

- `$PGSC_RUN/work/`
- `$PGSC_RUN/.nextflow/`
- `$NXF_HOME`

In the same terminal, return to `$PGSC_RUN`.
Repeat the calculation command with `-resume` added.
If you opened a new terminal, set the path variables again and activate the same environment first.

Keep the inputs and settings unchanged to reuse completed calculation steps.
Nextflow may regenerate the report to record the new calculation command.

## Request help

Keep the Nextflow log from `$PGSC_RUN/.nextflow.log` when requesting help.
Include the failed step and its error message.

Platform setup and storage behaviour depend on your workspace.
Use the [All of Us workflow guidance](https://support.researchallofus.org/hc/en-us/articles/4811899197076-Workflows-in-the-All-of-Us-Researcher-Workbench-Nextflow-and-Cromwell)
for platform-specific instructions.
This Conda route still needs validation in All of Us before we can describe it as supported there.

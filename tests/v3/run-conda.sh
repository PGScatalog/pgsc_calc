#!/usr/bin/env bash
# Run the production workflow and reference scoring in the prepared VM runtime.
set -euo pipefail
if [[ $# == 0 ]]; then
    echo "Usage: $0 /absolute/path/to/conda/environment [-resume]" >&2
    exit 2
fi
prefix=$1
shift
repo=$(cd "$(dirname "$0")/../.." && pwd)
run_dir=${V3_RUN_DIR:-"$repo/work/integration-v3-conda"}
mkdir -p "$run_dir"
run_dir=$(cd "$run_dir" && pwd)
conda run --no-capture-output --prefix "$prefix" bash -euo pipefail -c '
    repo=$1
    run_dir=$2
    prefix=$3
    shift 3
    cd "$run_dir"
    export NXF_OFFLINE=true
    baseline_trace=
    for argument in "$@"; do
        if [[ $argument == -resume ]]; then
            traces=(results/pipeline_info/execution_trace_*.txt)
            baseline_trace=${traces[${#traces[@]}-1]}
            if [[ ! -f $baseline_trace ]]; then
                echo "Run validation once without -resume before checking task reuse." >&2
                exit 2
            fi
            break
        fi
    done
    if [ ! -f fixture/raw_score.txt.gz ]; then python "$repo/tests/v3/fixture.py"; fi
    nextflow run "$repo/main.nf" -profile conda --conda_env "$prefix" \
      -c "$repo/tests/v3/resources.config" \
      --input "$run_dir/fixture/samplesheet.csv" --scorefile "$run_dir/fixture/raw_score.txt.gz" \
      --target_build GRCh38 --outdir "$run_dir/results" -ansi-log false "$@"
    if [[ -n $baseline_trace ]]; then
        traces=(results/pipeline_info/execution_trace_*.txt)
        resumed_trace=${traces[${#traces[@]}-1]}
        python "$repo/tests/v3/check_conda_resume.py" "$baseline_trace" "$resumed_trace"
    fi
    serial_dir=$(mktemp -d)
    pgsc_calc run --target_genomes \
      "$run_dir/fixture/chr1.batch0.vcf.gz:1" "$run_dir/fixture/chr1.batch1.vcf.gz:1" \
      "$run_dir/fixture/chr2.batch0.vcf.gz:2" "$run_dir/fixture/chr2.batch1.vcf.gz:2" \
      --sampleset prototype --format vcf --score_paths "$run_dir/fixture/score.txt.gz" \
      --threads 1 --max_memory_gb 1 --out_dir "$serial_dir"
    cp "$serial_dir/scores.txt.gz" "$run_dir/serial-scores.txt.gz"
    python "$repo/tests/v3/compare.py"
    test -s results/report.html
    test -s results/genotypes.zarr.zip
    test -z "$(find results -name "*.parquet" -print -quit)"
' bash "$repo" "$run_dir" "$prefix" "$@"

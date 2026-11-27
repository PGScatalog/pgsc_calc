#!/usr/bin/env bash
# Prepare the shared runtime before starting a single-VM alpha.2 run.
set -euo pipefail

if [[ $# != 1 || $1 == -* ]]; then
    echo "Usage: $0 /absolute/path/to/new/conda/environment" >&2
    exit 2
fi
prefix=$1
if [[ $prefix != /* ]]; then
    echo 'The environment prefix must be an absolute path.' >&2
    exit 2
fi
if [[ -e $prefix || -L $prefix ]]; then
    echo "Refusing to replace an existing path: $prefix. Choose a new environment prefix." >&2
    exit 2
fi
if [[ $(uname -s) != Linux ]]; then
    echo 'This runtime is intended for a Linux VM.' >&2
    exit 2
fi
command -v conda >/dev/null || { echo 'Install Miniforge and put conda on PATH first.' >&2; exit 2; }
repo=$(cd "$(dirname "$0")/.." && pwd)
python_commit=61ba47b0d115fbbb4707ea81983713d6f077a683

# nodefaults in the file and strict priority exclude user-configured default channels.
CONDA_CHANNEL_PRIORITY=strict CONDA_CHANNELS=conda-forge,bioconda conda env create --prefix "$prefix" --file "$repo/environments/alpha2.yml"

# Quarto's conda-forge package uses these external runtime components.
conda env config vars set --prefix "$prefix" \
    CONDA_CHANNEL_PRIORITY=strict \
    CONDA_CHANNELS=conda-forge,bioconda \
    JAVA_HOME="$prefix/lib/jvm" \
    JAVA_CMD="$prefix/lib/jvm/bin/java" \
    QUARTO_DENO="$prefix/bin/deno" \
    QUARTO_DENO_DOM="$prefix/lib/deno_dom.so" \
    QUARTO_PANDOC="$prefix/bin/pandoc" \
    QUARTO_ESBUILD="$prefix/bin/esbuild" \
    QUARTO_TYPST="$prefix/bin/typst" \
    QUARTO_TYPST_GATHER="$prefix/bin/typst-gather" \
    QUARTO_DART_SASS="$prefix/bin/sass" \
    QUARTO_SHARE_PATH="$prefix/share/quarto" \
    QUARTO_CONDA_PREFIX="$prefix"

conda run --no-capture-output --prefix "$prefix" bash -euo pipefail -c '
    prefix=$1
    python_commit=$2
    export UV_PYTHON_DOWNLOADS=never UV_LINK_MODE=copy PYTHONNOUSERSITE=1
    git init "$prefix/pygscatalog"
    git -C "$prefix/pygscatalog" remote add origin https://github.com/PGScatalog/pygscatalog.git
    git -C "$prefix/pygscatalog" fetch --depth 1 origin "$python_commit"
    git -C "$prefix/pygscatalog" checkout --detach FETCH_HEAD
    test "$(git -C "$prefix/pygscatalog" rev-parse HEAD)" = "$python_commit"
    cd "$prefix/pygscatalog/pgscatalog.utils"
    uv export --frozen --no-dev --no-editable --no-hashes --package pgscatalog-utils \
        --format requirements-txt --output-file "$prefix/pgsc_calc-python-requirements.txt"
    uv pip install --python "$prefix/bin/python" --no-deps \
        --requirement "$prefix/pgsc_calc-python-requirements.txt"
    uv pip check --python "$prefix/bin/python"
    conda list --explicit --prefix "$prefix" > "$prefix/pgsc_calc-conda-explicit.txt"
    for stage in load match match-combine score combine; do pgsc_calc "$stage" --help >/dev/null; done
    pgscatalog-format --help >/dev/null
    command -v bgenix
    command -v 7z
    nextflow -version
    nextflow plugin install nf-schema@2.4.2
    quarto --version
    Rscript -e '\''for (p in c("jsonlite", "dplyr", "tidyr", "stringr", "purrr", "ggplot2", "DT", "tibble", "forcats", "readr")) library(p, character.only=TRUE)'\''
    printf "%s\n" "$python_commit" > "$prefix/pgsc_calc-python-commit.txt"
' bash "$prefix" "$python_commit"

printf '\nRuntime ready: %s\nLaunch with: -profile conda --conda_env %s\n' "$prefix" "$prefix"

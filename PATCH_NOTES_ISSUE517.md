# Fix: ancestry PCA variant filters collapse on single-sample targets

Patch branch for [PGScatalog/pgsc_calc#517](https://github.com/PGScatalog/pgsc_calc/issues/517).

## The defect

For a single-sample target, the minor allele frequency *of the target* can only take two values:
`0.0` for a homozygous site and `0.5` for a heterozygous site. The PCA variant filter uses
`--maf_target`, and unless the comparison is a strict `>= 0`, every homozygous site is dropped and the
ancestry PCA is computed from heterozygotes alone. The projected sample then lands far outside every
reference cloud.

Measured on a confirmed North-West-European genome at v2.3.0 (`72ee54f`):

| Quantity | Value |
| --- | --- |
| PC1 for the sample | `+17.12` |
| PC1 range, 503 EUR reference samples | `-16.6 … -4.9` |
| PC1 range, 652 AFR reference samples | `-23.6 … +59.8` |
| Reported | `Most similar population: AFR (1, 100%)` |
| peddy, same genotypes | `EUR`, PC1 `-0.4898` inside the EUR cluster |

Since `percentile_MostSimilarPop` and both `Z_norm*` columns key off the assignment, every percentile
in a single-sample run is normalised against the wrong population even when the raw `SUM` is correct.

Prior art in this repo: #333 and #343 describe the same symptom. #333 traced it to exactly this filter
and the `>= 0` case was fixed, but a single sample still gets a degenerate target MAF, and a user has
to know to override `pca_maf_target` by hand.

## The change

- new `params.pca_single_sample` (default `false`)
- when true, `INTERSECT_VARIANTS` disables the target MAF filter (`0.0`) and the target missingness
  filter (`1.0`) instead of applying the population defaults

This is the `--single_sample` flag discussed in #333, scoped to the ancestry path. Default behaviour is
unchanged, so existing multi-sample runs are untouched.

## Ruled out before filing

Sample duplication (single sample reproduces the five-sample score to 10 dp), allele orientation
(100.0% identical coding across 1,737,570 shared variants, 0 swaps), variant sparsity (73,741
intersected variants on chr16 alone), the `<= 0` MAF fix (`pca_maf_target` is already `0` by default),
normalisation method (`--normalization_method mean` gives identical PCs and assignment), and
configuration (`-profile test,docker` passes).

## Evidence

Bulky artefacts live in a public gist so they do not bloat the diff:
https://gist.github.com/Rotor101riot/4b47329b89e48b9141609c1212b99891 — run log, projected
target PCs, reference PC sample.

Small artefacts stay in `evidence/issue517/`: `pop_summary.csv`, the score file, the trimmed config
and the sample sheet. Note that Nextflow overwrites `.nextflow.log` per invocation, so the logged run
is from the last of the series, not the first.

## Cross-check prerequisites (third-party, not this repo)

The independent peddy check needed two local fixes; both are recorded here because they affect
reproduction:

1. **peddy 0.4.8 vs NumPy >= 2** — `peddy/pca.py` uses `np.fromstring(..., dtype=np.uint8)` in binary
   mode, removed in NumPy 2.

   ```diff
   - tmp = np.fromstring(gzip.open(f, 'rb').read(), dtype=np.uint8).astype(np.int32)
   + tmp = np.frombuffer(gzip.open(f, 'rb').read(), dtype=np.uint8).astype(np.int32)
   ```

2. **`--plot` aborts on a single sample** — projection and the SVM call complete, then plotting raises
   `ValueError: need at least one array to concatenate` and exits 1 before writing `.peddy.ped`. Run
   without `--plot`; all data outputs are produced.

Sequence used: concatenate the imputed VCFs, bgzip and tabix-index, minimal PED
(`AUS001_1  AUS001_1  0  0  1  -9`), then
`peddy -p 2 --prefix out combined.vcf.gz sample.ped` against the bundled GRCh37 sites (passing
`--sites hg19` fails — only `hg38` is special-cased). Read `ancestry-prediction` from
`out.peddy.ped`.

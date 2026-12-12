process INTERSECT_VARIANTS {
    // labels are defined in conf/modules.config
    label 'process_single'
    label 'pgscatalog_utils' // controls conda, docker, + singularity options

    tag "$meta.id chromosome $meta.chrom"

    storeDir ((params.genotypes_cache ? file(params.genotypes_cache) : workDir) / "ancestry" / "intersected")

    conda "${task.ext.conda}"

    container "${ workflow.containerEngine == 'singularity' &&
        !task.ext.singularity_pull_docker_container ?
        "${task.ext.singularity}${task.ext.singularity_version}" :
        "${task.ext.docker}${task.ext.docker_version}" }"

    input:
    tuple val(meta), path(geno), path(pheno), path(variants), path(vmiss), path(afreq),
        path(ref_geno), path(ref_pheno), path(ref_variants)

    output:
    tuple val(id), path("${output}.txt.gz"), emit: intersection
    path "intersect_counts_${meta.chrom}.txt", emit: intersect_count
    path "versions.yml", emit: versions

    script:
    def mem_mb = task.memory.toMega() // plink is greedy
    def file_format = meta.is_pfile ? 'pvar' : 'bim'
    // With a single sample, target MAF is 0.0 (hom) or 0.5 (het); any MAF filter except a
    // strict >= 0 comparison drops every homozygous site and biases PCA onto heterozygotes.
    // Disable both target filters for single-sample runs.
    def maf_target = params.pca_single_sample ? 0.0 : params.pca_maf_target
    def geno_miss = params.pca_single_sample ? 1.0 : params.pca_geno_miss_target
    id = meta.subMap('id', 'build', 'n_chrom', 'chrom')
    output = "${meta.id}_${meta.chrom}_matched"
    """
    pgscatalog-intersect --ref $ref_variants \
        --target $variants \
        --chrom $meta.chrom \
        --maf_target $maf_target \
        --geno_miss $geno_miss \
        --outdir . \
        -v

    n_matched=\$(sed -n '3p' intersect_counts_${meta.chrom}.txt)

    if [ \$n_matched == "0" ]
    then
        echo "ERROR: No variants in intersection"
        exit 1
    else
        mv matched_variants.txt.gz ${output}.txt.gz
    fi

    cat <<-END_VERSIONS > versions.yml
    ${task.process.tokenize(':').last()}:
        pgscatalog.match: \$(echo \$(python -c 'import pgscatalog.match; print(pgscatalog.match.__version__)'))
    END_VERSIONS
    """
}

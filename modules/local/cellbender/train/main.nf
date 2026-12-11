process CELLBENDER_TRAIN {
    tag "$meta.id"
    label 'process_medium'
    label 'process_long'
    label 'process_gpu'

    conda "${projectDir}/modules/nf-core/cellbender/removebackground/environment.yml"
    container "${ task.ext.use_gpu ? 'us.gcr.io/broad-dsde-methods/cellbender:0.3.2' :
        workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container ?
        'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/eb/ebcf140f995f79fcad5c17783622e000550ff6f171771f9fc4233484ee6f63cf/data':
        'community.wave.seqera.io/library/cellbender_webcolors:156d413fdfc16cdb' }"

    input:
    tuple val(meta), path(h5ad)

    output:
    tuple val(meta), path(h5ad), path("ckpt.tar.gz"), emit: checkpoint
    tuple val(meta), path("${prefix}_train.log")    , emit: log
    tuple val("${task.process}"), val('cellbender'), eval('cellbender --version'), emit: versions_cellbender, topic: versions

    when:
        task.ext.when == null || task.ext.when

    script:
        prefix = task.ext.prefix ?: "${meta.id}"
        args = task.ext.args ?: ""
        use_gpu = task.ext.use_gpu ? "--cuda" : ""
        checkpoint_mins = task.ext.checkpoint_mins ?: 7.0
        // Regex of the log line that marks the end of training / start of the CPU-bound posterior phase.
        // Override with ext.train_done_regex if the CellBender version prints something different.
        done_regex = task.ext.train_done_regex ?: "Constructing posterior|Creating posterior|Computing posterior|Posterior"
        """
        TMPDIR=. cellbender remove-background \\
            ${args} \\
            --cpu-threads ${task.cpus} \\
            --checkpoint ckpt.tar.gz \\
            --checkpoint-mins ${checkpoint_mins} \\
            ${use_gpu} \\
            --input ${h5ad} \\
            --output ${prefix}_tmp.h5 > ${prefix}_train.log 2>&1 &

        CB_PID=\$!

        # Stop as soon as training is done so the GPU is released before the CPU-only posterior phase.
        while kill -0 \$CB_PID 2>/dev/null; do
            if grep -qE "${done_regex}" ${prefix}_train.log; then
                sleep 5
                kill -TERM \$CB_PID 2>/dev/null || true
                break
            fi
            sleep 5
        done
        wait \$CB_PID || true

        if [ ! -s ckpt.tar.gz ]; then
            echo "ERROR: ckpt.tar.gz was not created during training." >&2
            tail -n 50 ${prefix}_train.log >&2
            exit 1
        fi
        """

    stub:
        prefix = task.ext.prefix ?: "${meta.id}"
        """
        touch "${prefix}_train.log"
        echo "" | gzip > ckpt.tar.gz
        """
}

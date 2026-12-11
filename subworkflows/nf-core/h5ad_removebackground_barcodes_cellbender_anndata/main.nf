//
// Apply cellbender and anndata to h5ad for background and empty droplet removal
//
include { CELLBENDER_REMOVEBACKGROUND } from '../../../modules/nf-core/cellbender/removebackground'
include { CELLBENDER_TRAIN            } from '../../../modules/local/cellbender/train'
include { CELLBENDER_ESTIMATE         } from '../../../modules/local/cellbender/estimate'
include { ANNDATA_BARCODES            } from '../../../modules/nf-core/anndata/barcodes'

workflow H5AD_REMOVEBACKGROUND_BARCODES_CELLBENDER_ANNDATA {

    take:
    ch_unfiltered // channel: [mandatory] meta, h5ad

    main:
    if (params.cellbender_two_stage) {
        // Stage 1: GPU training (stops once the checkpoint is written)
        CELLBENDER_TRAIN(ch_unfiltered)
        // Stage 2: CPU-only posterior estimation from the checkpoint
        CELLBENDER_ESTIMATE(CELLBENDER_TRAIN.out.checkpoint)
        ch_barcodes = CELLBENDER_ESTIMATE.out.barcodes
    } else {
        CELLBENDER_REMOVEBACKGROUND(ch_unfiltered)
        ch_barcodes = CELLBENDER_REMOVEBACKGROUND.out.barcodes
    }

    ANNDATA_BARCODES(ch_unfiltered.join(ch_barcodes))

    emit:
    h5ad = ANNDATA_BARCODES.out.h5ad  // channel: [ val(meta), path(h5ad) ]
}

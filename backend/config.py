# 文件: /DATABASE-1/cowpea_api/app/config.py

# 基础路径
BASE_GFF = "/DATABASE-1/Cowpea_Hifi/01_DB/genome_gff3"
BASE_FA = "/DATABASE-1/Cowpea_Hifi/01_DB/genome_fa"

# 基因组配置清单
# key: URL里用的短ID (assembly_id)
# name: 显示名
# gff: 文件名
# fasta: 文件名
ASSEMBLIES = {
    "it97": {
        "name": "vigun.IT97K-499-35.gnm1",
        "gff": f"{BASE_GFF}/vigun.IT97K-499-35.gnm1.ann2.FD7K.gene_models_main.gff3.gz",
        "fasta": f"{BASE_FA}/vigun.IT97K-499-35.gnm1.QnBW.genome_main.fna.gz",
        "jbrowse_id": "vigun.IT97K-499-35.gnm1"
    },
    "cb5-2": {
        "name": "vigun.CB5-2.gnm1",
        "gff": f"{BASE_GFF}/vigun.CB5-2.gnm1.ann1.0GKC.gene_models_main.gff3.gz",
        "fasta": f"{BASE_FA}/vigun.CB5-2.gnm1.WDTB.genome_main.fna.gz",
        "jbrowse_id": "vigun.CB5-2.gnm1"
    },
    "sanzi": {
        "name": "vigun.Sanzi.gnm1",
        "gff": f"{BASE_GFF}/vigun.Sanzi.gnm1.ann1.HFH8.gene_models_main.gff3.gz",
        "fasta": f"{BASE_FA}/vigun.Sanzi.gnm1.YNCM.genome_main.fna.gz",
        "jbrowse_id": "vigun.Sanzi.gnm1"
    },
    "suvita2": {
        "name": "vigun.Suvita2.gnm1",
        "gff": f"{BASE_GFF}/vigun.Suvita2.gnm1.ann1.1PF6.gene_models_main.gff3.gz",
        "fasta": f"{BASE_FA}/vigun.Suvita2.gnm1.5QLL.genome_main.fna.gz",
        "jbrowse_id": "vigun.Suvita2.gnm1"
    },
    "tz30": {
        "name": "vigun.TZ30.gnm1",
        "gff": f"{BASE_GFF}/vigun.TZ30.gnm1.ann2.59NL.gene_models_main.gff3.gz",
        "fasta": f"{BASE_FA}/vigun.TZ30.gnm1.TX9W.genome_main.fna.gz",
        "jbrowse_id": "vigun.TZ30.gnm1"
    },
    "ucr779": {
        "name": "vigun.UCR779.gnm1",
        "gff": f"{BASE_GFF}/vigun.UCR779.gnm1.ann1.VF6G.gene_models_main.gff3.gz",
        "fasta": f"{BASE_FA}/vigun.UCR779.gnm1.M7KZ.genome_main.fna.gz",
        "jbrowse_id": "vigun.UCR779.gnm1"
    },
    "xiabao": {
        "name": "vigun.Xiabao_II.gnm1",
        "gff": f"{BASE_GFF}/vigun.Xiabao_II.gnm1.ann1.4JFL.gene_models_main.gff3.gz",
        "fasta": f"{BASE_FA}/vigun.Xiabao_II.gnm1.WDBP.genome_main.fna.gz",
        "jbrowse_id": "vigun.Xiabao_II.gnm1"
    },
    "zn016": {
        "name": "vigun.ZN016.gnm1",
        "gff": f"{BASE_GFF}/vigun.ZN016.gnm1.ann2.C7YV.gene_models_main.gff3.gz",
        "fasta": f"{BASE_FA}/vigun.ZN016.gnm1.997F.genome_main.fna.gz",
        "jbrowse_id": "vigun.ZN016.gnm1"
    }
}

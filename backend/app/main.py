import sqlite3
import os
import subprocess
from fastapi import FastAPI, Query, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import PlainTextResponse
from app.config import ASSEMBLIES, BASE_DIR, DB_FILE

app = FastAPI(title="Cowpea Adapter API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# === VCF Configuration ===
# Ensure this path is absolutely correct and accessible
VCF_FILE = "/var/www/jbrowse2/cowpea_YSD20_vs_SRR22136228.reheader.vcf.gz"

def get_db_connection():
    conn = sqlite3.connect(DB_FILE)
    conn.row_factory = sqlite3.Row 
    return conn

# === Core Logic ===

def find_gene_in_db(assembly: str, query: str):
    if not os.path.exists(DB_FILE): return None
    if assembly not in ASSEMBLIES: return None

    conn = get_db_connection()
    c = conn.cursor()
    
    # Priority: Exact Match
    sql = "SELECT * FROM features WHERE assembly = ? AND (id = ? OR name = ?) LIMIT 1"
    c.execute(sql, (assembly, query, query))
    row = c.fetchone()
    
    # Fallback: Fuzzy/Suffix Match
    if not row:
        sql_like = "SELECT * FROM features WHERE assembly = ? AND (id LIKE ? OR name LIKE ?) LIMIT 1"
        c.execute(sql_like, (assembly, f"%{query}", f"%{query}"))
        row = c.fetchone()
        
    conn.close()
    if row: return dict(row)
    return None

def search_genes_fuzzy(query: str, assembly: str = None, limit: int = 20):
    if not os.path.exists(DB_FILE): return []
    conn = get_db_connection()
    c = conn.cursor()
    search_term = f"%{query}%"
    
    if assembly and assembly != 'all':
        sql = """
            SELECT id, assembly, name, description, type 
            FROM features 
            WHERE assembly = ? AND (id LIKE ? OR name LIKE ? OR description LIKE ?)
            ORDER BY length(id) ASC LIMIT ?
        """
        c.execute(sql, (assembly, search_term, search_term, search_term, limit))
    else:
        sql = """
            SELECT id, assembly, name, description, type 
            FROM features 
            WHERE id LIKE ? OR name LIKE ? OR description LIKE ?
            ORDER BY length(id) ASC LIMIT ?
        """
        c.execute(sql, (search_term, search_term, search_term, limit))

    rows = c.fetchall()
    conn.close()
    return [dict(r) for r in rows]

def get_fasta_seq(assembly: str, seqid: str, start: int, end: int, strand: str):
    conf = ASSEMBLIES.get(assembly)
    if not conf: return "Error: Unknown assembly"
    fasta_path = conf['fasta']
    
    region = f"{seqid}:{start}-{end}"
    cmd = ["samtools", "faidx", fasta_path, region]
    
    try:
        result = subprocess.run(cmd, capture_output=True, text=True)
        if result.returncode != 0:
            return f"Error running samtools: {result.stderr}"
        return result.stdout
    except Exception as e:
        return f"Error: {str(e)}"

# ✨ Core Fix: VCF Variant Extraction
def fetch_variants_from_vcf(seqid: str, start: int, end: int):
    if not os.path.exists(VCF_FILE):
        print(f"VCF not found at: {VCF_FILE}")
        return []
        
    # Tabix expects 'chr:start-end' format
    region = f"{seqid}:{start}-{end}"
    cmd = ["tabix", VCF_FILE, region]
    
    variants = []
    try:
        result = subprocess.run(cmd, capture_output=True, text=True)
        if result.returncode != 0:
            # Tabix might return non-zero if region is invalid or file issues
            return []
            
        for line in result.stdout.splitlines():
            cols = line.split('\t')
            if len(cols) < 5: continue
            variants.append({
                "seqid": cols[0], 
                "pos": int(cols[1]), 
                "ref": cols[3], 
                "alt": cols[4], 
                "info": cols[7]
            })
    except Exception as e:
        print(f"Tabix execution error: {e}")
        return []
    return variants

# === Endpoints ===

@app.get("/")
def root():
    return {"ok": True}

@app.get("/api/v1/assemblies")
def list_assemblies():
    return [{"id": k, "name": v["name"]} for k, v in ASSEMBLIES.items()]

@app.get("/api/v1/search")
def search(q: str = Query(..., min_length=2), assembly: str = Query(None)):
    results = search_genes_fuzzy(q, assembly)
    return {"query": q, "assembly": assembly, "results": results}

@app.get("/api/v1/a/{assembly}/gene/{gene_id}")
def gene(assembly: str, gene_id: str):
    feat = find_gene_in_db(assembly, gene_id)
    if not feat: raise HTTPException(status_code=404, detail=f"Gene {gene_id} not found in {assembly}")
    return {
        "assembly": assembly,
        "gene_id": feat['id'], 
        "full_id": feat['full_id'],
        "name": feat['name'],
        "description": feat['description'], 
        "location": {"seqid": feat['seqid'],"start": feat['start'],"end": feat['end'],"strand": feat['strand']}
    }

@app.get("/api/v1/a/{assembly}/seq/{gene_id}", response_class=PlainTextResponse)
def get_sequence(assembly: str, gene_id: str):
    feat = find_gene_in_db(assembly, gene_id)
    if not feat: raise HTTPException(status_code=404, detail="Gene not found")
    return get_fasta_seq(assembly, feat['seqid'], feat['start'], feat['end'], feat['strand'])

@app.get("/api/v1/a/{assembly}/expression/gene/{gene_id}")
def expression(assembly: str, gene_id: str):
    return {"gene_id": gene_id, "samples": [{"tissue": "leaf", "value": 12.3}, {"tissue": "root", "value": 3.4}]}

@app.get("/api/v1/a/{assembly}/variants/region")
def variants_region(assembly: str, seqid: str, start: int, end: int, sampleset: str = "all"):
    # Logic: Currently only 'it97' has a configured VCF file
    if assembly == 'it97':
        vars_list = fetch_variants_from_vcf(seqid, start, end)
        return {
            "region": {"seqid": seqid, "start": start, "end": end}, 
            "count": len(vars_list), 
            "variants": vars_list
        }
    
    # For other assemblies, return empty list (no error)
    return {
        "region": {"seqid": seqid}, 
        "count": 0, 
        "variants": []
    }

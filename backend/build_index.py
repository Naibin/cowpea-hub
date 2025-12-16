# 文件: /DATABASE-1/cowpea_api/build_index.py
import gzip
import sqlite3
import os
import urllib.parse
from app.config import ASSEMBLIES # 引入配置

DB_FILE = "cowpea.db"

def parse_attributes(attr_str):
    attrs = {}
    for item in attr_str.split(";"):
        if "=" in item:
            key, val = item.split("=", 1)
            val = urllib.parse.unquote(val)
            attrs[key] = val
    return attrs

def build_db():
    print(f"🔄 Rebuilding {DB_FILE} for ALL assemblies...")
    if os.path.exists(DB_FILE):
        os.remove(DB_FILE)
        
    conn = sqlite3.connect(DB_FILE)
    c = conn.cursor()

    # ✨ 核心变化：增加了 assembly 字段
    c.execute('''
        CREATE TABLE features (
            id TEXT,
            assembly TEXT,  -- 新增：区分基因组 (如 it97, sanzi)
            full_id TEXT,
            type TEXT,
            seqid TEXT,
            start INTEGER,
            end INTEGER,
            strand TEXT,
            name TEXT,
            description TEXT,
            PRIMARY KEY (id, assembly) -- 联合主键，防止不同基因组有重名ID
        )
    ''')
    # 创建索引
    c.execute('CREATE INDEX idx_search ON features (id, assembly)')
    c.execute('CREATE INDEX idx_desc ON features (description)')

    total_count = 0

    # 🔄 循环处理每个基因组
    for asm_id, conf in ASSEMBLIES.items():
        gff_path = conf['gff']
        print(f"📖 Processing [{asm_id}]: {gff_path}")
        
        if not os.path.exists(gff_path):
            print(f"   ⚠️ File not found: {gff_path}")
            continue

        count = 0
        try:
            with gzip.open(gff_path, 'rt') as f:
                for line in f:
                    if line.startswith("#"): continue
                    parts = line.strip().split("\t")
                    if len(parts) < 9: continue

                    feat_type = parts[2]
                    if feat_type not in ['gene', 'mRNA']: continue

                    attrs = parse_attributes(parts[8])
                    full_id = attrs.get('ID', '')
                    name = attrs.get('Name', '')
                    note = attrs.get('Note', '') or attrs.get('description', '')
                    
                    short_id = name if name else full_id.split('.')[-1]
                    if len(short_id) < 5: short_id = full_id

                    c.execute('''
                        INSERT OR IGNORE INTO features 
                        (id, assembly, full_id, type, seqid, start, end, strand, name, description)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ''', (
                        short_id, asm_id, full_id, feat_type, 
                        parts[0], int(parts[3]), int(parts[4]), parts[6], 
                        name, note
                    ))
                    count += 1
                    
            print(f"   ✅ Indexed {count} features for {asm_id}")
            total_count += count

        except Exception as e:
            print(f"   ❌ Error processing {asm_id}: {e}")

    conn.commit()
    conn.close()
    print(f"\n🎉 All Done! Total {total_count} features indexed.")

if __name__ == "__main__":
    build_db()

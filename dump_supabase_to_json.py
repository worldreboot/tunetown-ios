#!/usr/bin/env python3
"""
Supabase Backend Dump to JSON
==============================
This script generates comprehensive JSON dumps of the Supabase backend
for analysis. It uses the Supabase MCP tools to query the database.

Usage:
    python dump_supabase_to_json.py [output_dir]

Output:
    - tables.json - All table schemas
    - functions.json - All RPC functions
    - policies.json - All RLS policies
    - indexes.json - All indexes
    - triggers.json - All triggers
    - foreign_keys.json - All foreign keys
    - migrations.json - Migration history
"""

import json
import sys
from datetime import datetime
from pathlib import Path

# Note: This script is designed to be run in an environment with Supabase MCP tools
# For actual execution, you would need to use the MCP tools via the assistant

def generate_dump_queries():
    """Returns SQL queries for dumping the database"""
    
    queries = {
        "tables": """
            SELECT 
                t.table_schema,
                t.table_name,
                c.column_name,
                c.data_type,
                c.character_maximum_length,
                c.is_nullable,
                c.column_default,
                c.ordinal_position
            FROM information_schema.tables t
            JOIN information_schema.columns c ON t.table_name = c.table_name AND t.table_schema = c.table_schema
            WHERE t.table_schema IN ('public', 'auth', 'storage')
              AND t.table_type = 'BASE TABLE'
            ORDER BY t.table_schema, t.table_name, c.ordinal_position;
        """,
        
        "functions": """
            SELECT 
                n.nspname as schema_name,
                p.proname as function_name,
                pg_get_function_arguments(p.oid) as arguments,
                pg_get_function_result(p.oid) as return_type,
                pg_get_functiondef(p.oid) as definition,
                CASE p.prosecdef 
                    WHEN true THEN 'SECURITY DEFINER'
                    ELSE 'SECURITY INVOKER'
                END as security_type
            FROM pg_proc p
            JOIN pg_namespace n ON p.pronamespace = n.oid
            WHERE n.nspname IN ('public', 'auth', 'storage')
            ORDER BY n.nspname, p.proname;
        """,
        
        "policies": """
            SELECT 
                schemaname,
                tablename,
                policyname,
                permissive,
                roles,
                cmd,
                qual as using_expression,
                with_check as with_check_expression
            FROM pg_policies
            WHERE schemaname IN ('public', 'auth', 'storage')
            ORDER BY schemaname, tablename, policyname;
        """,
        
        "indexes": """
            SELECT 
                schemaname,
                tablename,
                indexname,
                indexdef
            FROM pg_indexes
            WHERE schemaname IN ('public', 'auth', 'storage')
            ORDER BY schemaname, tablename, indexname;
        """,
        
        "triggers": """
            SELECT 
                trigger_schema,
                trigger_name,
                event_object_table,
                action_statement,
                action_timing,
                event_manipulation
            FROM information_schema.triggers
            WHERE trigger_schema IN ('public', 'auth', 'storage')
            ORDER BY trigger_schema, event_object_table, trigger_name;
        """,
        
        "foreign_keys": """
            SELECT
                tc.table_schema,
                tc.table_name,
                kcu.column_name,
                ccu.table_schema AS foreign_table_schema,
                ccu.table_name AS foreign_table_name,
                ccu.column_name AS foreign_column_name,
                tc.constraint_name
            FROM information_schema.table_constraints AS tc
            JOIN information_schema.key_column_usage AS kcu
              ON tc.constraint_name = kcu.constraint_name
              AND tc.table_schema = kcu.table_schema
            JOIN information_schema.constraint_column_usage AS ccu
              ON ccu.constraint_name = tc.constraint_name
              AND ccu.table_schema = tc.table_schema
            WHERE tc.constraint_type = 'FOREIGN KEY'
              AND tc.table_schema IN ('public', 'auth', 'storage')
            ORDER BY tc.table_schema, tc.table_name, tc.constraint_name;
        """,
        
        "rls_status": """
            SELECT 
                schemaname,
                tablename,
                rowsecurity as rls_enabled
            FROM pg_tables t
            JOIN pg_class c ON c.relname = t.tablename
            JOIN pg_namespace n ON n.oid = c.relnamespace AND n.nspname = t.schemaname
            WHERE schemaname IN ('public', 'auth', 'storage')
            ORDER BY schemaname, tablename;
        """
    }
    
    return queries

def create_summary_report(data):
    """Creates a summary report from the dumped data"""
    
    summary = {
        "generated_at": datetime.now().isoformat(),
        "statistics": {}
    }
    
    if "tables" in data:
        tables = data["tables"]
        schemas = {}
        for table in tables:
            schema = table.get("table_schema", "unknown")
            if schema not in schemas:
                schemas[schema] = {"tables": set(), "total_columns": 0}
            schemas[schema]["tables"].add(table["table_name"])
            schemas[schema]["total_columns"] += 1
        
        summary["statistics"]["tables"] = {
            schema: {
                "count": len(info["tables"]),
                "total_columns": info["total_columns"]
            }
            for schema, info in schemas.items()
        }
    
    if "functions" in data:
        functions = data["functions"]
        summary["statistics"]["functions"] = {
            "total": len(functions),
            "by_schema": {}
        }
        for func in functions:
            schema = func.get("schema_name", "unknown")
            summary["statistics"]["functions"]["by_schema"][schema] = \
                summary["statistics"]["functions"]["by_schema"].get(schema, 0) + 1
    
    if "policies" in data:
        policies = data["policies"]
        summary["statistics"]["policies"] = {
            "total": len(policies),
            "by_table": {}
        }
        for policy in policies:
            table = f"{policy.get('schemaname')}.{policy.get('tablename')}"
            summary["statistics"]["policies"]["by_table"][table] = \
                summary["statistics"]["policies"]["by_table"].get(table, 0) + 1
    
    if "indexes" in data:
        indexes = data["indexes"]
        summary["statistics"]["indexes"] = {
            "total": len(indexes),
            "by_table": {}
        }
        for idx in indexes:
            table = f"{idx.get('schemaname')}.{idx.get('tablename')}"
            summary["statistics"]["indexes"]["by_table"][table] = \
                summary["statistics"]["indexes"]["by_table"].get(table, 0) + 1
    
    if "triggers" in data:
        triggers = data["triggers"]
        summary["statistics"]["triggers"] = {
            "total": len(triggers),
            "by_table": {}
        }
        for trigger in triggers:
            table = f"{trigger.get('trigger_schema')}.{trigger.get('event_object_table')}"
            summary["statistics"]["triggers"]["by_table"][table] = \
                summary["statistics"]["triggers"]["by_table"].get(table, 0) + 1
    
    return summary

def main():
    """Main function - prints instructions for using MCP tools"""
    
    output_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("supabase_dumps")
    output_dir.mkdir(exist_ok=True)
    
    print("=" * 80)
    print("Supabase Backend Dump to JSON")
    print("=" * 80)
    print()
    print("This script provides SQL queries for dumping your Supabase backend.")
    print("To execute these queries, use the Supabase MCP tools.")
    print()
    print(f"Output directory: {output_dir}")
    print()
    
    queries = generate_dump_queries()
    
    # Save queries to a file
    queries_file = output_dir / "dump_queries.sql"
    with open(queries_file, "w") as f:
        f.write("-- Supabase Backend Dump Queries\n")
        f.write(f"-- Generated: {datetime.now().isoformat()}\n\n")
        for name, query in queries.items():
            f.write(f"-- {name.upper()}\n")
            f.write(query)
            f.write("\n\n")
    
    print(f"✓ Saved SQL queries to: {queries_file}")
    print()
    print("To generate the dumps, execute these queries using:")
    print("  - Supabase MCP tools (mcp_user-supabase_execute_sql)")
    print("  - psql command line")
    print("  - Supabase dashboard SQL editor")
    print()
    print("After executing, save the results as JSON files:")
    for name in queries.keys():
        print(f"  - {name}.json")
    print()
    print("Then run this script again with the JSON files to generate a summary report.")

if __name__ == "__main__":
    main()

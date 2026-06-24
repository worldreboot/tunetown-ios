-- ============================================================================
-- Supabase Backend Complete Dump Script
-- ============================================================================
-- This script generates comprehensive dumps of:
-- 1. All table schemas with columns
-- 2. All RPC functions with full definitions
-- 3. All RLS policies
-- 4. All indexes
-- 5. All triggers
-- 6. All foreign keys
-- 7. Migration history
-- ============================================================================

-- ============================================================================
-- 1. TABLE SCHEMAS
-- ============================================================================
\echo '=== TABLE SCHEMAS ==='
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

-- ============================================================================
-- 2. RPC FUNCTIONS (Complete Definitions)
-- ============================================================================
\echo '=== RPC FUNCTIONS ==='
SELECT 
    n.nspname as schema_name,
    p.proname as function_name,
    pg_get_function_arguments(p.oid) as arguments,
    pg_get_function_result(p.oid) as return_type,
    pg_get_functiondef(p.oid) as definition
FROM pg_proc p
JOIN pg_namespace n ON p.pronamespace = n.oid
WHERE n.nspname IN ('public', 'auth', 'storage')
ORDER BY n.nspname, p.proname;

-- ============================================================================
-- 3. RLS POLICIES
-- ============================================================================
\echo '=== RLS POLICIES ==='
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

-- ============================================================================
-- 4. INDEXES
-- ============================================================================
\echo '=== INDEXES ==='
SELECT 
    schemaname,
    tablename,
    indexname,
    indexdef
FROM pg_indexes
WHERE schemaname IN ('public', 'auth', 'storage')
ORDER BY schemaname, tablename, indexname;

-- ============================================================================
-- 5. TRIGGERS
-- ============================================================================
\echo '=== TRIGGERS ==='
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

-- ============================================================================
-- 6. FOREIGN KEYS
-- ============================================================================
\echo '=== FOREIGN KEYS ==='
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

-- ============================================================================
-- 7. MIGRATION HISTORY
-- ============================================================================
\echo '=== MIGRATION HISTORY ==='
SELECT version, name 
FROM supabase_migrations.schema_migrations 
ORDER BY version;

-- ============================================================================
-- 8. TABLE STATISTICS
-- ============================================================================
\echo '=== TABLE STATISTICS ==='
SELECT 
    schemaname,
    tablename,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) AS size,
    (SELECT count(*) FROM information_schema.columns 
     WHERE table_schema = schemaname AND table_name = tablename) AS column_count
FROM pg_tables
WHERE schemaname IN ('public', 'auth', 'storage')
ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC;

-- ============================================================================
-- 9. FUNCTION SECURITY
-- ============================================================================
\echo '=== FUNCTION SECURITY ==='
SELECT 
    n.nspname as schema_name,
    p.proname as function_name,
    CASE p.prosecdef 
        WHEN true THEN 'SECURITY DEFINER'
        ELSE 'SECURITY INVOKER'
    END as security_type,
    pg_get_function_arguments(p.oid) as arguments
FROM pg_proc p
JOIN pg_namespace n ON p.pronamespace = n.oid
WHERE n.nspname = 'public'
ORDER BY p.proname;

-- ============================================================================
-- 10. RLS ENABLED TABLES
-- ============================================================================
\echo '=== RLS STATUS ==='
SELECT 
    schemaname,
    tablename,
    rowsecurity as rls_enabled
FROM pg_tables t
JOIN pg_class c ON c.relname = t.tablename
JOIN pg_namespace n ON n.oid = c.relnamespace AND n.nspname = t.schemaname
WHERE schemaname IN ('public', 'auth', 'storage')
ORDER BY schemaname, tablename;

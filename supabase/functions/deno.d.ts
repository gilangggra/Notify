// Ambient type declarations for Supabase Edge Functions (Deno runtime)
// so standard TypeScript language servers in VS Code / IDE resolve Deno & esm.sh imports cleanly.

declare namespace Deno {
  const env: {
    get(key: string): string | undefined;
  };
  function serve(
    handler: (req: Request) => Response | Promise<Response>,
  ): void;
}

declare module 'https://esm.sh/@supabase/supabase-js@2' {
  export interface SupabaseQueryResult<T = unknown> {
    data: T | null;
    error: { message: string } | null;
  }

  export interface SupabaseQueryBuilder<T = Record<string, unknown>>
    extends PromiseLike<SupabaseQueryResult<T[]>> {
    select(columns?: string): SupabaseQueryBuilder<T>;
    eq(column: string, value: unknown): SupabaseQueryBuilder<T>;
    gte(column: string, value: unknown): SupabaseQueryBuilder<T>;
    limit(count: number): SupabaseQueryBuilder<T>;
    maybeSingle(): Promise<SupabaseQueryResult<T>>;
    upsert(
      values: Record<string, unknown> | Array<Record<string, unknown>>,
      options?: { onConflict?: string },
    ): Promise<SupabaseQueryResult<T[]>>;
    delete(): SupabaseQueryBuilder<T>;
  }

  export interface SupabaseClient {
    auth: {
      getUser(): Promise<{
        data: { user: { id: string; email?: string } | null };
        error: { message: string } | null;
      }>;
    };
    from(table: string): SupabaseQueryBuilder;
    rpc(
      fn: string,
      params?: Record<string, unknown>,
    ): Promise<SupabaseQueryResult<Array<Record<string, unknown>>>>;
  }

  export function createClient(
    supabaseUrl: string,
    supabaseKey: string,
    options?: {
      global?: {
        headers?: Record<string, string>;
      };
    },
  ): SupabaseClient;
}

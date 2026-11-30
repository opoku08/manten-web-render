import pg from 'pg';

pg.types.setTypeParser(1082, (value) => value);
const driver = new pg.Pool({
  connectionString: Deno.env.get('SUPABASE_DB_URL'),
  max: 2,
  connectionTimeoutMillis: 5000,
  idleTimeoutMillis: 10000,
});
driver.on('error', (error) => console.error('PostgreSQL:', error.code));

async function begin(client) {
  await client.query('BEGIN');
  await client.query('SET LOCAL ROLE manten_api');
  await client.query('SET LOCAL search_path TO manten, pg_catalog');
}

export const pool = {
  async connect() {
    const client = await driver.connect();
    return {
      query: (sql, values) => sql === 'BEGIN' ? begin(client) : client.query(sql, values),
      release: () => client.release(),
    };
  },
  async query(sql, values, actor) {
    const client = await this.connect();
    try {
      await client.query('BEGIN');
      if (actor) await client.query("SELECT set_config('manten.actor', $1, true)", [actor]);
      const result = await client.query(sql, values);
      await client.query('COMMIT');
      return result;
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  },
};

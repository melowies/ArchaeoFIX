import psycopg2

DB_NAME = "archaeofix"
ADMIN_DB = "postgres"
USER = "postgres"
PASSWORD = "postgres"
HOST = "127.0.0.1"
PORT = 5433


def main() -> None:
    conn = psycopg2.connect(
        dbname=ADMIN_DB,
        user=USER,
        password=PASSWORD,
        host=HOST,
        port=PORT,
    )
    conn.autocommit = True
    cur = conn.cursor()

    cur.execute(
        "SELECT pg_terminate_backend(pid) "
        "FROM pg_stat_activity "
        "WHERE datname = %s AND pid != pg_backend_pid();",
        (DB_NAME,),
    )
    cur.execute(f"DROP DATABASE IF EXISTS {DB_NAME}")
    cur.execute(f"CREATE DATABASE {DB_NAME}")

    cur.close()
    conn.close()
    print(f"Database {DB_NAME} recreated successfully.")


if __name__ == "__main__":
    main()

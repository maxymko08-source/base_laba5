"""Integration check: creates and removes its own MySQL schema; preserves mydb data.

Run from the repository root: .venv/Scripts/python.exe app/tests/check_lab5.py
"""
import sys
import uuid
from pathlib import Path

import pymysql
from flask import Flask
from sqlalchemy.engine import URL

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'app'))
from app import load_config
from my_project import init_app, db


def execute_script(cursor, source):
    """Read this project's line-oriented DELIMITER scripts."""
    delimiter, buffer = ';', ''
    for line in source.splitlines():
        line = line.strip()
        if not line or line.startswith('--') or line.upper().startswith('USE '):
            continue
        if line.upper().startswith('DELIMITER '):
            delimiter = line.split()[1]
            continue
        buffer += line + '\n'
        if buffer.rstrip().endswith(delimiter):
            cursor.execute(buffer.rstrip()[:-len(delimiter)])
            while cursor.nextset():
                pass
            buffer = ''
    assert not buffer.strip(), 'Unterminated SQL statement'


def main():
    cfg = load_config(str(ROOT / 'app/config/app.yml'))['database']
    name = 'lab5_test_' + uuid.uuid4().hex
    conn = pymysql.connect(host=cfg['host'], port=int(cfg['port']),
                           user=cfg['user'], password=cfg['password'], autocommit=True)
    cur = conn.cursor()
    app = None
    try:
        cur.execute(f'CREATE DATABASE `{name}` CHARACTER SET utf8mb3')
        cur.execute(f'USE `{name}`')
        cur.execute('SET FOREIGN_KEY_CHECKS=0')
        tables = ['car_brands', 'car_categories', 'car_models', 'locations', 'cars',
                  'fine_types', 'users', 'rental_statuses', 'rentals', 'fines',
                  'payments', 'services', 'rental_services', 'user_passports']
        for table in tables:
            cur.execute(f'SHOW CREATE TABLE `{cfg["name"]}`.`{table}`')
            ddl = cur.fetchone()[1]
            import re
            ddl = re.sub(r' AUTO_INCREMENT=\d+', '', ddl)
            cur.execute(ddl)
        cur.execute('SET FOREIGN_KEY_CHECKS=1')
        execute_script(cur, (ROOT / 'app/data.sql').read_text(encoding='utf-8'))
        source = (ROOT / 'lab5.sql').read_text(encoding='utf-8')
        execute_script(cur, source)
        app = Flask(__name__)
        app.config['SQLALCHEMY_DATABASE_URI'] = URL.create(
            'mysql+pymysql', username=cfg['user'], password=cfg['password'],
            host=cfg['host'], port=int(cfg['port']), database=name)
        init_app(app)
        client = app.test_client()

        def post(path, body=None, status=201):
            response = client.post('/api/lab5/' + path, json=body)
            assert response.status_code == status, response.get_json()
            return response.get_json()

        def rejected(sql):
            try:
                cur.execute(sql)
            except pymysql.MySQLError as error:
                assert error.args[0] == 1644, error
            else:
                raise AssertionError('Trigger failed to reject: ' + sql)

        post('insert-brand', {'brand_name': "Test's \\ brand"})
        post('insert-brand', {'brand_name': ' '}, 400)
        post('insert-brand', [], 400)
        for _ in range(2):
            cur.execute('SELECT COUNT(*) FROM car_brands')
            before = cur.fetchone()[0]
            rows = post('insert-10-noname-brands')['records']
            cur.execute('SELECT COUNT(*) FROM car_brands')
            assert cur.fetchone()[0] == before + 10
            assert len(rows) == 10 and all(r['brand_name'].startswith('Noname') for r in rows)
        body = dict(user_email='o.kovalenko@mail.ua', license_plate='AA1234BB',
                    start_date='2024-01-10', service_name='GPS Navigation', quantity=2)
        assert post('add-rental-service', body)['data']['quantity'] == 2
        cur.execute('SELECT COUNT(*) FROM rental_services WHERE rentals_id=1 AND services_id=1')
        assert cur.fetchone()[0] == 2
        post('add-rental-service', dict(body, quantity=0), 400)
        post('add-rental-service', dict(body, service_name='Missing'), 400)
        post('add-rental-service', dict(body, start_date='2020-01-01'), 400)
        cur.execute("INSERT INTO services (services_name, price) VALUES ('GPS Navigation', 10)")
        post('add-rental-service', body, 400)
        cur.execute('SELECT fn_get_avg_daily_price(), ROUND(AVG(daily_price), 2) FROM car_categories')
        a, b = cur.fetchone()
        assert a == b
        assert client.get('/api/lab5/categories-above-avg').status_code == 200
        review = post('car-reviews', dict(rating=5, cars_id=1))
        post('car-reviews', dict(rating=5, cars_id=999999), 400)
        rejected(f'UPDATE car_reviews SET cars_id=999999 WHERE id={review["id"]}')
        rejected('UPDATE cars SET id=999999 WHERE id=1')
        rejected('DELETE FROM cars WHERE id=1')
        rejected('DELETE FROM payments WHERE id=1')
        rejected("INSERT INTO car_categories (category_name,daily_price) VALUES ('Bad',200)")
        rejected('UPDATE car_categories SET daily_price=300 WHERE id=1')
        cur.execute("INSERT INTO users (first_name,last_name,email) VALUES ('Test','Audit','test@example.invalid')")
        user_id = cur.lastrowid
        cur.execute('DELETE FROM users WHERE id=%s', (user_id,))
        cur.execute('SELECT COUNT(*) FROM users_delete_audit WHERE deleted_user_id=%s AND deleted_at IS NOT NULL', (user_id,))
        assert cur.fetchone()[0] == 1
        created = set()
        cur.execute('SELECT id,brand_name FROM car_brands')
        original = set(cur.fetchall())
        for _ in range(2):
            result = post('run-cursor-split')['details']
            names = [result['table_1_created'], result['table_2_created']]
            assert not created.intersection(names)
            created.update(names)
            parts = []
            cur.execute('SHOW FULL COLUMNS FROM car_brands')
            columns = cur.fetchall()
            for table in names:
                cur.execute(f'SHOW FULL COLUMNS FROM `{table}`')
                assert cur.fetchall() == columns
                cur.execute(f'SELECT id,brand_name FROM `{table}`')
                parts.append(set(cur.fetchall()))
            assert not parts[0].intersection(parts[1])
            assert parts[0] | parts[1] == original
        execute_script(cur, source)
        cur.execute('SELECT COUNT(*) FROM car_reviews')
        assert cur.fetchone()[0] == 1
        cur.execute('SELECT COUNT(*) FROM users_delete_audit')
        assert cur.fetchone()[0] == 1
        print('PASS: all five procedures, Flask endpoints, triggers, cursor copies and safe reapplication')
    finally:
        if app:
            with app.app_context():
                db.session.remove()
                db.engine.dispose()
        cur.execute(f'DROP DATABASE IF EXISTS `{name}`')
        conn.close()


if __name__ == '__main__':
    main()

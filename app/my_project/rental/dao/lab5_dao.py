from sqlalchemy import text
from my_project import db


class Lab5DAO:
    @staticmethod
    def insert_brand_procedure(brand_name: str) -> dict:
        """Calls sp_insert_car_brand(:name)"""
        result = db.session.execute(
            text("CALL sp_insert_car_brand(:name)"),
            {"name": brand_name}
        )
        row = result.fetchone()
        db.session.commit()
        return dict(row._mapping) if row else {}

    @staticmethod
    def add_rental_service_by_name(user_email: str, license_plate: str, start_date: str, service_name: str, quantity: int) -> dict:
        """Calls sp_add_rental_service_by_name(:email, :plate, :start, :sname, :qty)"""
        result = db.session.execute(
            text("CALL sp_add_rental_service_by_name(:email, :plate, :start, :sname, :qty)"),
            {"email": user_email, "plate": license_plate, "start": start_date, "sname": service_name, "qty": quantity}
        )
        row = result.fetchone()
        db.session.commit()
        return dict(row._mapping) if row else {}

    @staticmethod
    def insert_10_noname_brands() -> list[dict]:
        """Calls sp_insert_10_noname_brands()"""
        result = db.session.execute(text("CALL sp_insert_10_noname_brands()"))
        rows = result.fetchall()
        db.session.commit()
        return [dict(r._mapping) for r in rows]

    @staticmethod
    def get_categories_above_avg() -> list[dict]:
        """Calls sp_get_categories_above_avg() which calls fn_get_avg_daily_price() in SELECT"""
        result = db.session.execute(text("CALL sp_get_categories_above_avg()"))
        rows = result.fetchall()
        return [dict(r._mapping) for r in rows]

    @staticmethod
    def run_cursor_split() -> dict:
        """Calls sp_split_brands_cursor() to create 2 dynamic tables and randomly copy rows via cursor"""
        result = db.session.execute(text("CALL sp_split_brands_cursor()"))
        row = result.fetchone()
        db.session.commit()
        return dict(row._mapping) if row else {}

    @staticmethod
    def insert_car_review(rating: int, comment: str, cars_id: int) -> dict:
        """Inserts into car_reviews table (which uses triggers instead of FK)"""
        db.session.execute(
            text("INSERT INTO car_reviews (rating, comment, cars_id) VALUES (:r, :c, :cid)"),
            {"r": rating, "c": comment, "cid": cars_id}
        )
        last_id = db.session.execute(text("SELECT LAST_INSERT_ID()")).scalar()
        db.session.commit()
        return {
            "id": last_id,
            "rating": rating,
            "comment": comment,
            "cars_id": cars_id,
            "message": "Review inserted successfully (validated by trigger)"
        }

    @staticmethod
    def get_audit_logs() -> list[dict]:
        """Reads logs from users_delete_audit populated by AFTER DELETE trigger"""
        result = db.session.execute(text("SELECT * FROM users_delete_audit ORDER BY id DESC"))
        rows = result.fetchall()
        return [dict(r._mapping) for r in rows]

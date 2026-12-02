from datetime import date
from my_project import db
from flask import request, jsonify
from sqlalchemy.exc import SQLAlchemyError
from my_project.rental.service.lab5_service import Lab5Service

_svc = Lab5Service()


def insert_brand_proc():
    """POST /api/lab5/insert-brand — Parametrized insert via stored procedure"""
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        return jsonify({"error": "JSON object is required"}), 400
    brand_name = data.get("brand_name")
    if not isinstance(brand_name, str) or not brand_name.strip() or len(brand_name) > 45:
        return jsonify({"error": "Field 'brand_name' is required"}), 400
    try:
        result = _svc.insert_brand(brand_name)
        return jsonify({"message": "Brand inserted via procedure", "data": result}), 201
    except SQLAlchemyError as e:
        db.session.rollback()
        return jsonify({"error": str(e.orig) if hasattr(e, "orig") else str(e)}), 400


def add_rental_service_proc():
    """POST /api/lab5/add-rental-service — M:M insertion by real name (service_name)"""
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        return jsonify({"error": "JSON object is required"}), 400
    user_email = data.get("user_email")
    license_plate = data.get("license_plate")
    start_date = data.get("start_date")
    service_name = data.get("service_name")
    quantity = data.get("quantity", 1)

    if not all(isinstance(v, str) and v.strip() for v in (user_email, license_plate, start_date, service_name)):
        return jsonify({"error": "user_email, license_plate, start_date and service_name are required strings"}), 400
    if type(quantity) is not int or quantity <= 0:
        return jsonify({"error": "quantity must be a positive integer"}), 400
    try:
        date.fromisoformat(start_date)
    except ValueError:
        return jsonify({"error": "start_date must be an ISO date (YYYY-MM-DD)"}), 400

    try:
        result = _svc.add_rental_service(user_email, license_plate, start_date, service_name, quantity)
        return jsonify({"message": "Service linked to rental via procedure", "data": result}), 201
    except SQLAlchemyError as e:
        db.session.rollback()
        return jsonify({"error": str(e.orig) if hasattr(e, "orig") else str(e)}), 400


def insert_10_noname_proc():
    """POST /api/lab5/insert-10-noname-brands — Inserts 10 rows formatted <Noname+№>"""
    try:
        result = _svc.insert_10_noname_brands()
        return jsonify({"message": "10 Noname records inserted", "records": result}), 201
    except SQLAlchemyError as e:
        db.session.rollback()
        return jsonify({"error": str(e.orig) if hasattr(e, "orig") else str(e)}), 400


def categories_above_avg():
    """GET /api/lab5/categories-above-avg — Calls procedure that invokes function in SELECT"""
    try:
        result = _svc.get_categories_above_avg()
        return jsonify({"categories": result}), 200
    except SQLAlchemyError as e:
        db.session.rollback()
        return jsonify({"error": str(e.orig) if hasattr(e, "orig") else str(e)}), 400


def run_cursor_split_proc():
    """POST /api/lab5/run-cursor-split — Cursor procedure dynamically creates 2 tables and copies rows randomly"""
    try:
        result = _svc.run_cursor_split()
        return jsonify({"message": "Cursor execution completed", "details": result}), 201
    except SQLAlchemyError as e:
        db.session.rollback()
        return jsonify({"error": str(e.orig) if hasattr(e, "orig") else str(e)}), 400


def add_car_review():
    """POST /api/lab5/car-reviews — Tests 1:M relationship with trigger integrity check (no FK)"""
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        return jsonify({"error": "JSON object is required"}), 400
    rating = data.get("rating")
    comment = data.get("comment", "")
    cars_id = data.get("cars_id")

    if rating is None or cars_id is None:
        return jsonify({"error": "Fields 'rating' and 'cars_id' are required"}), 400

    try:
        result = _svc.create_car_review(rating, comment, cars_id)
        return jsonify(result), 201
    except SQLAlchemyError as e:
        db.session.rollback()
        return jsonify({
            "error": "Trigger integrity check failed",
            "details": str(e.orig) if hasattr(e, "orig") else str(e)
        }), 400


def get_audit_logs():
    """GET /api/lab5/audit-logs — Returns audit log table populated by AFTER DELETE trigger"""
    try:
        logs = _svc.get_audit_logs()
        return jsonify({"audit_logs": logs}), 200
    except SQLAlchemyError as e:
        db.session.rollback()
        return jsonify({"error": str(e.orig) if hasattr(e, "orig") else str(e)}), 400

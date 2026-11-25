from flask import Blueprint
from my_project.rental.controller import lab5_controller as ctrl

lab5_bp = Blueprint("lab5", __name__, url_prefix="/api/lab5")

# 1. Завдання 1: Таблиця без FK + цілісність через тригери
lab5_bp.post("/car-reviews")(ctrl.add_car_review)

# 2.a) Параметризована вставка через збережену процедуру
lab5_bp.post("/insert-brand")(ctrl.insert_brand_proc)

# 2.b) Вставка зв'язку M:M за реально-існуючими значеннями (назва послуги)
lab5_bp.post("/add-rental-service")(ctrl.add_rental_service_proc)

# 2.c) Пакет/процедура вставки 10 рядків <Noname+№>
lab5_bp.post("/insert-10-noname-brands")(ctrl.insert_10_noname_proc)

# 2.d) Процедура з викликом функції (AVG) у SELECT
lab5_bp.get("/categories-above-avg")(ctrl.categories_above_avg)

# 2.e) Процедура з курсором: створення 2 таблиць + випадкове копіювання
lab5_bp.post("/run-cursor-split")(ctrl.run_cursor_split_proc)

# 3. Перегляд таблиці аудиту (для перевірки тригера видалення)
lab5_bp.get("/audit-logs")(ctrl.get_audit_logs)

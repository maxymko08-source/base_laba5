from my_project.rental.dao.lab5_dao import Lab5DAO


class Lab5Service:
    def insert_brand(self, brand_name: str) -> dict:
        return Lab5DAO.insert_brand_procedure(brand_name)

    def add_rental_service(self, user_email: str, license_plate: str, start_date: str, service_name: str, quantity: int) -> dict:
        return Lab5DAO.add_rental_service_by_name(user_email, license_plate, start_date, service_name, quantity)

    def insert_10_noname_brands(self) -> list[dict]:
        return Lab5DAO.insert_10_noname_brands()

    def get_categories_above_avg(self) -> list[dict]:
        return Lab5DAO.get_categories_above_avg()

    def run_cursor_split(self) -> dict:
        return Lab5DAO.run_cursor_split()

    def create_car_review(self, rating: int, comment: str, cars_id: int) -> dict:
        return Lab5DAO.insert_car_review(rating, comment, cars_id)

    def get_audit_logs(self) -> list[dict]:
        return Lab5DAO.get_audit_logs()

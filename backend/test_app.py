import pytest
from flask import Flask

@pytest.fixture
def client():
    app = Flask(__name__)
    
    @app.route('/health')
    def health():
        return "OK", 200

    @app.route('/api/products')
    def products():
        return {"products": []}, 200

    app.testing = True
    with app.test_client() as client:
        yield client

def test_health_endpoint(client):
    rv = client.get('/health')
    assert rv.status_code == 200
    assert b'OK' in rv.data

def test_products_endpoint(client):
    rv = client.get('/api/products')
    assert rv.status_code == 200
    assert b'products' in rv.data

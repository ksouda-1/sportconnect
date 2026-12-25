// Runs before every test file: point the app at a separate test database.
process.env.NODE_ENV = 'test';
process.env.DB_NAME = process.env.TEST_DB_NAME || 'sportconnect_test';
process.env.SMTP_HOST = ''; // never send real email from tests
process.env.BREVO_API_KEY = '';

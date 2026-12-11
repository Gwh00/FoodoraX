const express = require('express');
const mysql = require('mysql2/promise');
const cors = require('cors');
const bcrypt = require('bcrypt');
const multer = require('multer'); 
const path = require('path');
const fs = require('fs');
require('dotenv').config();

const app = express();
app.use(express.json());
app.use(cors());

const uploadDir = path.join(__dirname, 'uploads');
if (!fs.existsSync(uploadDir)) {
    fs.mkdirSync(uploadDir); 
}

const storage = multer.diskStorage({
    destination: function (req, file, cb) {
        cb(null, 'uploads/');
    },
    filename: function (req, file, cb) {
        cb(null, Date.now() + path.extname(file.originalname)); 
    }
});
const upload = multer({ storage: storage });

app.use('/uploads', express.static(path.join(__dirname, 'uploads')));

const pool = mysql.createPool({
    host: 'localhost',
    user: 'root',
    password: '',
    database: 'foodorax'
});

app.post('/api/login', async (req, res) => {
    const { email, password } = req.body;
    try {
        const [users] = await pool.query('SELECT * FROM users WHERE email = ?', [email]);
        if (users.length === 0) return res.status(401).json({ success: false, message: 'Invalid email or password.' });
        
        const user = users[0];
        const match = await bcrypt.compare(password, user.password_hash);
        if (!match && password !== user.password_hash) {
            return res.status(401).json({ success: false, message: 'Invalid email or password.' });
        }
        
        res.json({ success: true, message: 'Login successful', user_id: user.user_id, username: user.username });
    } catch (error) {
        res.status(500).json({ success: false, message: 'Internal server error.' });
    }
});

app.get('/api/meals', async (req, res) => {
    try {
        const [meals] = await pool.query(
            `SELECT m.*, r.name AS restaurant_name 
             FROM meals m 
             JOIN restaurants r ON m.restaurant_id = r.restaurant_id 
             WHERE m.quantity > 0`
        );
        res.json({ success: true, data: meals });
    } catch (error) {
        res.status(500).json({ success: false, message: 'Failed to fetch meals.' });
    }
});

app.post('/api/orders', async (req, res) => {
    const { user_id, meal_id, quantity, total_amount } = req.body;
    const orderQty = parseInt(quantity, 10) || 1;
    const pickupCode = Math.floor(1000 + Math.random() * 9000).toString();

    let connection;
    try {
        connection = await pool.getConnection();
        await connection.beginTransaction();

        const [stockResult] = await connection.query(
            'UPDATE meals SET quantity = quantity - ? WHERE meal_id = ? AND quantity >= ?',
            [orderQty, meal_id, orderQty]
        );

        if (stockResult.affectedRows === 0) {
            await connection.rollback();
            return res.status(400).json({ success: false, message: 'Item is sold out or insufficient stock.' });
        }

        const [orderResult] = await connection.query(
            'INSERT INTO orders (user_id, meal_id, quantity, total_amount, status, pickup_code) VALUES (?, ?, ?, ?, ?, ?)',
            [user_id, meal_id, orderQty, total_amount, 'Pending Pickup', pickupCode]
        );

        await connection.commit();
        res.json({
            success: true,
            order_id: orderResult.insertId,
            pickup_code: pickupCode,
            message: `Order placed successfully! Pickup Code: #${pickupCode}`
        });
    } catch (error) {
        if (connection) await connection.rollback();
        console.error('Place Order Error:', error);
        res.status(500).json({ success: false, message: 'Failed to place order.' });
    } finally {
        if (connection) connection.release();
    }
});

app.get('/api/orders/history/:userId', async (req, res) => {
    const userId = req.params.userId;
    try {
        const [orders] = await pool.query(
            `SELECT o.order_id, o.quantity, o.total_amount, o.status, o.pickup_code,
                    m.meal_id, m.name AS meal_name, m.category, m.original_price, m.image_url
             FROM orders o
             JOIN meals m ON o.meal_id = m.meal_id
             WHERE o.user_id = ?
             ORDER BY o.order_id DESC`,
            [userId]
        );
        res.json({ success: true, data: orders });
    } catch (error) {
        res.status(500).json({ success: false, message: 'Failed to fetch history.' });
    }
});

app.post('/api/mystery-box/buy', async (req, res) => {
    const { user_id, box_price, box_name } = req.body;
    const targetValue = box_price * 1.5;

    try {
        const connection = await pool.getConnection();
        await connection.beginTransaction();

        try {
            const [availableMeals] = await connection.query('SELECT * FROM meals WHERE quantity > 0 ORDER BY original_price DESC FOR UPDATE');
            if (availableMeals.length === 0) throw new Error('No surplus food available right now.');

            let selectedMeals = [];
            let currentOriginalValue = 0;

            let foodItemIndex = availableMeals.findIndex(m => (m.category === 'Food' || m.category === 'Healthy' || !m.category) && m.quantity > 0);
            if (foodItemIndex !== -1) {
                let foodItem = availableMeals[foodItemIndex];
                selectedMeals.push(foodItem);
                currentOriginalValue += parseFloat(foodItem.original_price);
                availableMeals[foodItemIndex].quantity -= 1;
            }

            let sideItemIndex = availableMeals.findIndex(m => (m.category === 'Beverage' || m.category === 'Dessert') && m.quantity > 0);
            if (sideItemIndex !== -1 && currentOriginalValue < targetValue) {
                let sideItem = availableMeals[sideItemIndex];
                selectedMeals.push(sideItem);
                currentOriginalValue += parseFloat(sideItem.original_price);
                availableMeals[sideItemIndex].quantity -= 1;
            }

            for (let i = 0; i < availableMeals.length; i++) {
                while (currentOriginalValue < targetValue && availableMeals[i].quantity > 0) {
                    selectedMeals.push(availableMeals[i]);
                    currentOriginalValue += parseFloat(availableMeals[i].original_price);
                    availableMeals[i].quantity -= 1;
                }
            }

            if (selectedMeals.length === 0) throw new Error('Not enough inventory to generate this tier of mystery box.');

            const splitPrice = (box_price / selectedMeals.length).toFixed(2);
            const pickupCode = Math.floor(1000 + Math.random() * 9000).toString(); // 生成 4 位取餐码

            for (let meal of selectedMeals) {
                await connection.query('UPDATE meals SET quantity = quantity - 1 WHERE meal_id = ?', [meal.meal_id]);
                await connection.query(
                    'INSERT INTO orders (user_id, meal_id, quantity, total_amount, status, pickup_code) VALUES (?, ?, 1, ?, ?, ?)',
                    [user_id, meal.meal_id, splitPrice, 'Pending Pickup', pickupCode]
                );
            }

            await connection.commit();
            connection.release();
            const wonItems = selectedMeals.map(m => m.name).join(' + ');
            res.json({
                success: true,
                pickup_code: pickupCode,
                message: `🎉 Got it! You unlocked: ${wonItems} (Original Value: RM ${currentOriginalValue.toFixed(2)})\n\n🔑 Pickup Code: #${pickupCode}`
            });
            
        } catch (err) {
            await connection.rollback();
            connection.release();
            throw err;
        }
    } catch (error) {
        res.status(500).json({ success: false, message: error.message || 'Failed to generate mystery box.' });
    }
});

app.post('/api/mystery-box/ai-checkout', async (req, res) => {
    const { user_id, box_price } = req.body;

    try {
        const connection = await pool.getConnection();

        const [rows] = await connection.query('SELECT * FROM meals WHERE quantity > 0');
        const availableMeals = Array.isArray(rows) ? rows : [];

        if (availableMeals.length === 0) {
            connection.release();
            return res.json({ success: false, message: 'No surplus food available right now.' });
        }

        const numericBoxPrice = parseFloat(box_price);
        const minTargetValue = numericBoxPrice * 1.5;

        let selectedMeals = [];
        let totalOriginal = 0;

        const shuffled = availableMeals.sort(() => 0.5 - Math.random());
        for (let meal of shuffled) {
            selectedMeals.push(meal);
            totalOriginal += parseFloat(meal.original_price || 0);
            if (totalOriginal >= minTargetValue) break;
        }

        const splitPrice = (numericBoxPrice / selectedMeals.length).toFixed(2);
        const pickupCode = Math.floor(1000 + Math.random() * 9000).toString();
        let wonItemNames = [];

        await connection.beginTransaction();

        try {
            for (let meal of selectedMeals) {
                wonItemNames.push(meal.name);
                await connection.query('UPDATE meals SET quantity = quantity - 1 WHERE meal_id = ?', [meal.meal_id]);
                await connection.query(
                    'INSERT INTO orders (user_id, meal_id, quantity, total_amount, status, pickup_code) VALUES (?, ?, 1, ?, ?, ?)',
                    [user_id, meal.meal_id, splitPrice, 'Pending Pickup', pickupCode]
                );
            }

            await connection.commit();
            connection.release();

            const revealedItems = selectedMeals.map(m => ({
                meal_id: m.meal_id,
                name: m.name,
                category: m.category || 'Food',
                original_price: parseFloat(m.original_price || 0),
                image_url: m.image_url || null
            }));

            const totalSaved = Math.max(0, totalOriginal - numericBoxPrice);

            res.json({
                success: true,
                pickup_code: pickupCode,
                box_price: numericBoxPrice,
                total_original_value: parseFloat(totalOriginal.toFixed(2)),
                total_saved: parseFloat(totalSaved.toFixed(2)),
                items: revealedItems,
                message: `AI Smart Box Unlocked: ${wonItemNames.join(' + ')}`
            });

        } catch (err) {
            await connection.rollback();
            connection.release();
            throw err;
        }
    } catch (error) {
        console.error('AI Box Error:', error);
        res.status(500).json({ success: false, message: error.message || 'Failed to process AI Box.' });
    }
});

app.post('/api/orders/verify-pickup', async (req, res) => {
    const { order_id, pickup_code } = req.body;

    if (!order_id || !pickup_code) {
        return res.status(400).json({ success: false, message: 'Please enter the 4-digit pickup code.' });
    }

    try {
        const [rows] = await pool.query('SELECT * FROM orders WHERE order_id = ?', [order_id]);
        if (rows.length === 0) {
            return res.status(404).json({ success: false, message: 'Order not found.' });
        }

        const order = rows[0];
        const cleanInput = String(pickup_code).trim();
        if (String(order.pickup_code) !== cleanInput) {
            return res.status(400).json({ success: false, message: 'Incorrect pickup code! Please check again.' });
        }

        if (order.pickup_code) {
            await pool.query("UPDATE orders SET status = 'Completed' WHERE pickup_code = ?", [cleanInput]);
        } else {
            await pool.query("UPDATE orders SET status = 'Completed' WHERE order_id = ?", [order_id]);
        }

        res.json({ success: true, message: 'Pickup verified! Order marked as Completed.' });
    } catch (error) {
        console.error('Verify Pickup Error:', error);
        res.status(500).json({ success: false, message: 'Server error during verification.' });
    }
});

app.get('/api/restaurant/:restaurantId/meals', async (req, res) => {
    const restaurantId = req.params.restaurantId;
    try {
        const [meals] = await pool.query(
            "SELECT * FROM meals WHERE restaurant_id = ? AND quantity > 0 ORDER BY meal_id DESC",
            [restaurantId]
        );
        res.json({ success: true, data: meals });
    } catch (error) {
        console.error('Fetch Meals Error:', error);
        res.status(500).json({ success: false, message: 'Failed to fetch meals.' });
    }
});

app.post('/api/restaurant/meals/add', upload.single('image'), async (req, res) => {
    const { restaurant_id, name, original_price, discounted_price, quantity, category } = req.body;
    const image_url = req.file ? `/uploads/${req.file.filename}` : null;
    const final_discount = (discounted_price && discounted_price.trim() !== '') ? discounted_price : original_price;

    try {
        const [result] = await pool.query(
            'INSERT INTO meals (restaurant_id, name, original_price, discounted_price, quantity, category, image_url) VALUES (?, ?, ?, ?, ?, ?, ?)',
            [restaurant_id, name, original_price, final_discount, quantity, category || 'Food', image_url]
        );
        res.json({ success: true, message: 'Item listed successfully!', meal_id: result.insertId });
    } catch (error) {
        console.error('Add Meal Error:', error);
        res.status(500).json({ success: false, message: 'Failed to add item.' });
    }
});

app.get('/api/restaurant/:restaurantId/orders', async (req, res) => {
    const restaurantId = req.params.restaurantId;
    try {
        const [rows] = await pool.query(
            `SELECT o.order_id, o.quantity, o.total_amount, o.status, o.pickup_code,
                    m.name AS meal_name, m.category, m.image_url,
                    u.username AS customer_name
             FROM orders o
             JOIN meals m ON o.meal_id = m.meal_id
             JOIN users u ON o.user_id = u.user_id
             WHERE m.restaurant_id = ?
             ORDER BY o.order_id DESC`,
            [restaurantId]
        );

        const groupedMap = new Map();

        for (const row of rows) {
            const code = (row.pickup_code || '').toString().trim();
            const key = code !== '' ? `code_${code}` : `order_${row.order_id}`;
            const amount = parseFloat(row.total_amount || 0);

            if (!groupedMap.has(key)) {
                groupedMap.set(key, {
                    order_id: row.order_id,
                    pickup_code: code,
                    customer_name: row.customer_name,
                    status: row.status,
                    total_amount: amount,
                    meal_name: row.meal_name,
                    items: [row]
                });
            } else {
                const existing = groupedMap.get(key);
                existing.total_amount += amount;
                existing.items.push(row);
                if (row.status === 'Pending Pickup') {
                    existing.status = 'Pending Pickup';
                }
                existing.meal_name = `Mystery Box Combo (${existing.items.length} items): ${existing.items.map(i => i.meal_name).join(' + ')}`;
            }
        }

        const consolidatedOrders = Array.from(groupedMap.values()).map(g => ({
            ...g,
            total_amount: g.total_amount.toFixed(2)
        }));

        res.json({ success: true, data: consolidatedOrders });
    } catch (error) {
        console.error('Fetch Merchant Orders Error:', error);
        res.status(500).json({ success: false, message: 'Failed to fetch merchant orders.' });
    }
});

app.put('/api/orders/:orderId/status', async (req, res) => {
    const orderId = req.params.orderId;
    const { status } = req.body;
    try {
        await pool.query('UPDATE orders SET status = ? WHERE order_id = ?', [status, orderId]);
        res.json({ success: true, message: 'Order status updated!' });
    } catch (error) {
        res.status(500).json({ success: false, message: 'Failed to update status.' });
    }
});

app.put('/api/restaurant/meals/:mealId', upload.single('image'), async (req, res) => {
    const mealId = req.params.mealId;
    const { name, original_price, discounted_price, quantity, category } = req.body;
    const final_discount = (discounted_price && discounted_price.trim() !== '') ? discounted_price : original_price;

    try {
        let query = 'UPDATE meals SET name=?, original_price=?, discounted_price=?, quantity=?, category=? WHERE meal_id=?';
        let params = [name, original_price, final_discount, quantity, category || 'Food', mealId];

        if (req.file) {
            query = 'UPDATE meals SET name=?, original_price=?, discounted_price=?, quantity=?, category=?, image_url=? WHERE meal_id=?';
            params = [name, original_price, final_discount, quantity, category || 'Food', `/uploads/${req.file.filename}`, mealId];
        }

        await pool.query(query, params);
        res.json({ success: true, message: 'Item updated successfully!' });
    } catch (error) {
        console.error('Edit Meal Error:', error);
        res.status(500).json({ success: false, message: 'Failed to update item.' });
    }
});

app.delete('/api/restaurant/meals/:mealId', async (req, res) => {
    const mealId = req.params.mealId;
    try {
        await pool.query('DELETE FROM orders WHERE meal_id = ?', [mealId]);
        await pool.query('DELETE FROM meals WHERE meal_id = ?', [mealId]);
        res.json({ success: true, message: 'Item permanently deleted!' });
    } catch (error) {
        console.error('Delete Meal Error:', error);
        res.status(500).json({ success: false, message: 'Failed to delete item.' });
    }
});

async function initBoxTimerColumns() {
    try {
        const [cols] = await pool.query("SHOW COLUMNS FROM restaurants LIKE 'box_start_time'");
        if (cols.length === 0) {
            await pool.query(
                "ALTER TABLE restaurants ADD COLUMN box_start_time VARCHAR(10) DEFAULT '19:00', ADD COLUMN box_end_time VARCHAR(10) DEFAULT '21:00'"
            );
            console.log('✅ 已自动为 restaurants 表添加 box_start_time 和 box_end_time 字段');
        }
    } catch (err) {
        console.error('Init Box Timer Columns Error:', err);
    }
}
initBoxTimerColumns();

function checkBoxWindowStatus(startStr, endStr) {
    const now = new Date();
    const currentMins = now.getHours() * 60 + now.getMinutes();

    const [sH, sM] = (startStr || '19:00').split(':').map(Number);
    const [eH, eM] = (endStr || '21:00').split(':').map(Number);
    const startMins = sH * 60 + sM;
    const endMins = eH * 60 + eM;

    if (startMins <= endMins) {
        return currentMins >= startMins && currentMins < endMins;
    } else {
        return currentMins >= startMins || currentMins < endMins;
    }
}

app.get('/api/restaurant/:restaurantId/box-timer', async (req, res) => {
    const restaurantId = req.params.restaurantId;
    try {
        const [rows] = await pool.query(
            'SELECT box_start_time, box_end_time FROM restaurants WHERE restaurant_id = ?',
            [restaurantId]
        );
        if (rows.length === 0) {
            return res.status(404).json({ success: false, message: 'Restaurant not found.' });
        }

        const startTime = rows[0].box_start_time || '19:00';
        const endTime = rows[0].box_end_time || '21:00';
        const isOpen = checkBoxWindowStatus(startTime, endTime);

        res.json({
            success: true,
            data: {
                box_start_time: startTime,
                box_end_time: endTime,
                is_open: isOpen
            }
        });
    } catch (error) {
        console.error('Get Box Timer Error:', error);
        res.status(500).json({ success: false, message: 'Failed to fetch box timer.' });
    }
});

app.put('/api/restaurant/:restaurantId/box-timer', async (req, res) => {
    const restaurantId = req.params.restaurantId;
    const { box_start_time, box_end_time } = req.body;

    if (!box_start_time || !box_end_time) {
        return res.status(400).json({ success: false, message: 'Start time and end time are required.' });
    }

    try {
        await pool.query(
            'UPDATE restaurants SET box_start_time = ?, box_end_time = ? WHERE restaurant_id = ?',
            [box_start_time, box_end_time, restaurantId]
        );
        res.json({
            success: true,
            message: 'Mystery Box timer updated!',
            data: {
                box_start_time,
                box_end_time,
                is_open: checkBoxWindowStatus(box_start_time, box_end_time)
            }
        });
    } catch (error) {
        console.error('Update Box Timer Error:', error);
        res.status(500).json({ success: false, message: 'Failed to update box timer.' });
    }
});

app.post('/api/mystery-box/unlock', async (req, res) => {
    const { user_id, restaurant_id, box_tier, box_price, min_value } = req.body;
    const targetUserId = user_id || 2;
    const targetRestaurantId = restaurant_id || 1;
    const price = parseFloat(box_price) || 8.0;
    const guaranteedValue = parseFloat(min_value) || price * 1.5;

    let conn;
    try {
        const [[rest]] = await pool.query(
            'SELECT box_start_time, box_end_time FROM restaurants WHERE restaurant_id = ?',
            [targetRestaurantId]
        );
        if (rest && !checkBoxWindowStatus(rest.box_start_time, rest.box_end_time)) {
            return res.status(400).json({
                success: false,
                message: `Mystery Box is only open from ${rest.box_start_time} to ${rest.box_end_time}.`
            });
        }

        conn = await pool.getConnection();
        await conn.beginTransaction();

        const [meals] = await conn.query(
            'SELECT meal_id, name, original_price, discounted_price, quantity, category, image_url FROM meals WHERE restaurant_id = ? AND quantity > 0 FOR UPDATE',
            [targetRestaurantId]
        );

        const unitPool = [];
        for (const m of meals) {
            for (let i = 0; i < m.quantity; i++) {
                unitPool.push({ ...m });
            }
        }

        const totalAvailableValue = unitPool.reduce((sum, item) => sum + parseFloat(item.original_price || 0), 0);
        if (unitPool.length === 0 || totalAvailableValue < guaranteedValue) {
            await conn.rollback();
            return res.status(400).json({
                success: false,
                message: `Not enough surplus stock to guarantee RM ${guaranteedValue.toFixed(2)} value for ${box_tier || 'Mystery Box'}.`
            });
        }

        for (let i = unitPool.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1));
            [unitPool[i], unitPool[j]] = [unitPool[j], unitPool[i]];
        }

        const selectedItems = [];
        let accumulatedWorth = 0;

        for (const candidate of unitPool) {
            selectedItems.push(candidate);
            accumulatedWorth += parseFloat(candidate.original_price || 0);
            if (accumulatedWorth >= guaranteedValue) {
                break;
            }
        }

        const pickupCode = Math.floor(1000 + Math.random() * 9000).toString();
        const perItemPaid = (price / selectedItems.length).toFixed(2);

        for (const item of selectedItems) {
            await conn.query(
                'UPDATE meals SET quantity = quantity - 1 WHERE meal_id = ? AND quantity > 0',
                [item.meal_id]
            );

            await conn.query(
                'INSERT INTO orders (user_id, meal_id, quantity, total_amount, status, pickup_code) VALUES (?, ?, 1, ?, ?, ?)',
                [targetUserId, item.meal_id, perItemPaid, 'Pending Pickup', pickupCode]
            );
        }

        await conn.commit();

        res.json({
            success: true,
            message: 'Mystery Box unlocked!',
            pickup_code: pickupCode,
            total_paid: price.toFixed(2),
            total_worth: accumulatedWorth.toFixed(2),
            items: selectedItems.map(i => ({
                meal_id: i.meal_id,
                meal_name: i.name,
                category: i.category || 'Food',
                original_price: parseFloat(i.original_price).toFixed(2),
                image_url: i.image_url
            }))
        });
    } catch (error) {
        if (conn) await conn.rollback();
        console.error('Unlock Mystery Box Error:', error);
        res.status(500).json({ success: false, message: 'Failed to unlock Mystery Box.' });
    } finally {
        if (conn) conn.release();
    }
});


app.listen(3000, () => {
    console.log('FoodoraX 后端服务器正在运行: http://localhost:3000');
});
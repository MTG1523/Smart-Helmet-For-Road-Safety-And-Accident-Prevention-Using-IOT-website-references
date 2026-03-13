// Import Firebase SDKs (using modules from the CDN)
import { initializeApp } from "https://www.gstatic.com/firebasejs/10.8.1/firebase-app.js";
import { getAuth, GoogleAuthProvider, signInWithPopup, onAuthStateChanged, signOut } from "https://www.gstatic.com/firebasejs/10.8.1/firebase-auth.js";
import { getFirestore, collection, query, orderBy, limit, onSnapshot } from "https://www.gstatic.com/firebasejs/10.8.1/firebase-firestore.js";

// Firebase Configuration extracted from google-services.json
const firebaseConfig = {
  apiKey: "AIzaSyCfdEOiM-i9Fo0fQvs1bL5NbT80_I5kGDM",
  authDomain: "smart-helmet-35809.firebaseapp.com",
  databaseURL: "https://smart-helmet-35809-default-rtdb.asia-southeast1.firebasedatabase.app",
  projectId: "smart-helmet-35809",
  storageBucket: "smart-helmet-35809.firebasestorage.app",
  messagingSenderId: "651121473041",
  appId: "1:651121473041:web:placeholder" // Web apps usually have a specific web app ID, but often just the project works for auth/db initially
};

// Initialize Firebase
const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
const db = getFirestore(app);
const provider = new GoogleAuthProvider();

// DOM Elements
const authScreen = document.getElementById('auth-screen');
const dashboardScreen = document.getElementById('dashboard-screen');
const loginBtn = document.getElementById('login-btn');
const logoutBtn = document.getElementById('logout-btn');

const userNameEl = document.getElementById('user-name');
const userEmailEl = document.getElementById('user-email');
const userAvatarEl = document.getElementById('user-avatar');

const lastUpdatedEl = document.getElementById('last-updated');
const liveDot = document.getElementById('live-dot');
const crashBanner = document.getElementById('crash-banner');

// Metric Elements
const valHelmet = document.getElementById('val-helmet');
const iconHelmet = document.getElementById('icon-helmet');
const cardHelmet = document.getElementById('card-helmet');

const valAlcohol = document.getElementById('val-alcohol');
const cardAlcohol = document.getElementById('card-alcohol');

const valAccel = document.getElementById('val-accel');
const cardAccel = document.getElementById('card-accel');

const valTilt = document.getElementById('val-tilt');
const cardTilt = document.getElementById('card-tilt');

// Map Variables
let map = null;
let marker = null;
let unsubscribeSensor = null;

// Chart Variables
let accelChart, tiltChart, alcoholChart;
const maxChartPoints = 20; // Keep last 20 readings on screen

// --- Authentication --- //

// Listen for Auth State Changes
onAuthStateChanged(auth, (user) => {
    if (user) {
        // User is signed in
        authScreen.classList.remove('active');
        dashboardScreen.classList.add('active');
        
        // Update Profile Header
        userNameEl.textContent = user.displayName || "Rider";
        userEmailEl.textContent = user.email;
        if (user.photoURL) {
            userAvatarEl.src = user.photoURL;
            userAvatarEl.classList.remove('default-avatar');
        }
        
        
        // Initialize Map & Charts & Start Listening to Data
        initMap();
        initCharts();
        startListeningToData(user.uid);
    } else {
        // User is signed out
        dashboardScreen.classList.remove('active');
        authScreen.classList.add('active');
        
        // Cleanup
        if (unsubscribeSensor) {
            unsubscribeSensor();
            unsubscribeSensor = null;
        }
        stopStaleTimer();
    }
});

loginBtn.addEventListener('click', () => {
    signInWithPopup(auth, provider).catch((error) => {
        console.error("Login Failed:", error);
        alert("Login failed: " + error.message);
    });
});

logoutBtn.addEventListener('click', () => {
    signOut(auth);
});


// --- Live Data & Map --- //

function initMap() {
    if (map) return; // Already initialized
    
    // Default to a generic location until GPS data arrives
    map = L.map('map').setView([0, 0], 2);
    
    L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
        attribution: '&copy; OpenStreetMap contributors'
    }).addTo(map);

    // Initial marker
    marker = L.marker([0,0]).addTo(map);
}

function initCharts() {
    // Shared chart options for a sleek look
    const commonOptions = {
        responsive: true,
        maintainAspectRatio: false,
        animation: { duration: 400 },
        plugins: { legend: { display: false } },
        scales: {
            x: { display: false }, // Hide X axis for sparkline feel
            y: { 
                beginAtZero: true,
                grid: { color: 'rgba(0,0,0,0.05)' }
            }
        },
        elements: {
            point: { radius: 0 } // Hide dots unless hovered
        }
    };

    // Acceleration Chart (Purple)
    const ctxAccel = document.getElementById('accelChart').getContext('2d');
    accelChart = new Chart(ctxAccel, {
        type: 'line',
        data: { labels: [], datasets: [{ data: [], borderColor: '#8b5cf6', backgroundColor: 'rgba(139, 92, 246, 0.1)', fill: true, tension: 0.4, borderWidth: 2 }] },
        options: { ...commonOptions, scales: { ...commonOptions.scales, y: { ...commonOptions.scales.y, max: 10000 } } }
    });

    // Tilt Chart (Teal)
    const ctxTilt = document.getElementById('tiltChart').getContext('2d');
    tiltChart = new Chart(ctxTilt, {
        type: 'line',
        data: { labels: [], datasets: [{ data: [], borderColor: '#14b8a6', backgroundColor: 'rgba(20, 184, 166, 0.1)', fill: true, tension: 0.4, borderWidth: 2 }] },
        options: { ...commonOptions, scales: { ...commonOptions.scales, y: { ...commonOptions.scales.y, max: 90 } } }
    });

    // Alcohol Chart (Blue)
    const ctxAlc = document.getElementById('alcoholChart').getContext('2d');
    alcoholChart = new Chart(ctxAlc, {
        type: 'line',
        data: { labels: [], datasets: [{ data: [], borderColor: '#3b82f6', backgroundColor: 'rgba(59, 130, 246, 0.1)', fill: true, tension: 0.4, borderWidth: 2 }] },
        options: { ...commonOptions, scales: { ...commonOptions.scales, y: { ...commonOptions.scales.y, max: 1000 } } }
    });
}

// Connection Status Timers
let staleDataTimer = null;

function markAsLive() {
    liveDot.className = 'dot green';
    lastUpdatedEl.textContent = `Updated: ${new Date().toLocaleTimeString()}`;
    
    // Reset timer to mark stale if no data in 10 seconds
    stopStaleTimer();
    staleDataTimer = setTimeout(() => {
        liveDot.className = 'dot grey';
        lastUpdatedEl.textContent = `Offline. Last seen: ${new Date().toLocaleTimeString()}`;
    }, 10000); // 10 seconds timeout
}

function stopStaleTimer() {
    if (staleDataTimer) clearTimeout(staleDataTimer);
}

function startListeningToData(uid) {
    const q = query(
        collection(db, "users", uid, "sensor_readings"),
        orderBy("timestamp", "desc"),
        limit(1)
    );

    unsubscribeSensor = onSnapshot(q, (snapshot) => {
        if (!snapshot.empty) {
            const data = snapshot.docs[0].data();
            updateDashboard(data);
        } else {
            console.log("No sensor data found for this user.");
            lastUpdatedEl.textContent = "No data history found.";
        }
    }, (error) => {
        console.error("Error listening to Firestore:", error);
        liveDot.className = 'dot red';
        lastUpdatedEl.textContent = "Connection error.";
    });
}

function updateDashboard(data) {
    markAsLive();

    const isHelmetWorn = data.isHelmetWorn || false;
    const accel = parseFloat(data.acceleration || 0);
    const alcohol = parseFloat(data.alcoholLevel || 0);
    const tilt = parseFloat(data.tiltAngle || 0);
    const crashDetected = data.crashDetected || false;
    
    // 1. Helmet Status
    if (isHelmetWorn) {
        valHelmet.textContent = "WORN";
        valHelmet.style.color = "var(--success)";
        iconHelmet.style.color = "var(--success)";
        cardHelmet.classList.remove('alert');
    } else {
        valHelmet.textContent = "OFF";
        valHelmet.style.color = "var(--text-secondary)";
        iconHelmet.style.color = "var(--text-secondary)";
        cardHelmet.classList.add('alert');
    }

    // 2. Alcohol Level
    valAlcohol.textContent = Math.round(alcohol);
    if (alcohol >= 300) {
        cardAlcohol.classList.add('alert');
    } else {
        cardAlcohol.classList.remove('alert');
    }

    // 3. Acceleration
    valAccel.textContent = Math.round(accel);
    if (accel >= 8000) {
        cardAccel.classList.add('alert');
    } else {
        cardAccel.classList.remove('alert');
    }

    // 4. Tilt Angle
    valTilt.textContent = Math.round(tilt);
    if (tilt > 45) {
        cardTilt.classList.add('alert');
    } else {
        cardTilt.classList.remove('alert');
    }

    // 5. General Crash Banner
    if (crashDetected) {
        crashBanner.classList.remove('hidden');
    } else {
        crashBanner.classList.add('hidden');
    }

    // 6. Map / GPS Update
    if (data.latitude && data.longitude && map && marker) {
        const latLng = [data.latitude, data.longitude];
        marker.setLatLng(latLng);
        map.setView(latLng, 15); // Zoom level 15
    }

    // 7. Update Charts
    updateChartData(accelChart, accel);
    updateChartData(tiltChart, tilt);
    updateChartData(alcoholChart, alcohol);
}

function updateChartData(chart, newValue) {
    if (!chart) return;
    
    const timeLabel = new Date().toLocaleTimeString();
    
    // Add new data
    chart.data.labels.push(timeLabel);
    chart.data.datasets[0].data.push(newValue);
    
    // Remove oldest data if we exceed max points to keep it rolling
    if (chart.data.labels.length > maxChartPoints) {
        chart.data.labels.shift();
        chart.data.datasets[0].data.shift();
    }
    
    chart.update('none'); // Update without full animation for smoother live data
}

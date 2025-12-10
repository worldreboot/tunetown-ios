#include "RhythmGameEngine.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <string>
#include <utility>

namespace {
constexpr const char* kTag = "RhythmGameEngine";
constexpr int kLaneCount = 3;
constexpr float kHighlightDuration = 0.35f;
constexpr float kMissFlashDuration = 0.4f;
constexpr float kNoteFadeDuration = 0.3f;
constexpr float kPi = 3.1415926535f;
constexpr float kMinSelectionCoverage = 0.05f;

// Pre-calculated Sin/Cos table for circles (Performance Optimization)
constexpr int kCircleSegments = 24;
std::array<std::pair<float, float>, kCircleSegments + 1> kUnitCircleTable;
bool kTableInitialized = false;

void initMathTables() {
    if (kTableInitialized) return;
    const float step = (2.0f * kPi) / static_cast<float>(kCircleSegments);
    for (int i = 0; i <= kCircleSegments; ++i) {
        float angle = step * static_cast<float>(i);
        kUnitCircleTable[i] = {std::cos(angle), std::sin(angle)};
    }
    kTableInitialized = true;
}

Color mixColor(const Color& from, const Color& to, float t) {
    const float clamped = std::max(0.0f, std::min(1.0f, t));
    Color result{};
    result.r = from.r + (to.r - from.r) * clamped;
    result.g = from.g + (to.g - from.g) * clamped;
    result.b = from.b + (to.b - from.b) * clamped;
    result.a = from.a + (to.a - from.a) * clamped;
    return result;
}

GLuint compileShader(GLenum type, const char* source) {
    GLuint shader = glCreateShader(type);
    glShaderSource(shader, 1, &source, nullptr);
    glCompileShader(shader);
    GLint compiled = 0;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &compiled);
    if (compiled == GL_FALSE) {
        GLint infoLen = 0;
        glGetShaderiv(shader, GL_INFO_LOG_LENGTH, &infoLen);
        std::string info(infoLen, '\0');
        if (infoLen > 1) {
            glGetShaderInfoLog(shader, infoLen, nullptr, info.data());
        }
        fprintf(stderr, "[%s] Shader compile error: %s\n", kTag, info.c_str());
        glDeleteShader(shader);
        return 0;
    }
    return shader;
}

GLuint buildProgram(const char* vertexSrc, const char* fragmentSrc) {
    GLuint vertexShader = compileShader(GL_VERTEX_SHADER, vertexSrc);
    GLuint fragmentShader = compileShader(GL_FRAGMENT_SHADER, fragmentSrc);
    if (vertexShader == 0 || fragmentShader == 0) {
        glDeleteShader(vertexShader);
        glDeleteShader(fragmentShader);
        return 0;
    }

    GLuint program = glCreateProgram();
    glAttachShader(program, vertexShader);
    glAttachShader(program, fragmentShader);
    glLinkProgram(program);

    GLint linked = 0;
    glGetProgramiv(program, GL_LINK_STATUS, &linked);
    if (linked == GL_FALSE) {
        GLint infoLen = 0;
        glGetProgramiv(program, GL_INFO_LOG_LENGTH, &infoLen);
        std::string info(infoLen, '\0');
        if (infoLen > 1) {
            glGetProgramInfoLog(program, infoLen, nullptr, info.data());
        }
        fprintf(stderr, "[%s] Program link error: %s\n", kTag, info.c_str());
        glDeleteProgram(program);
        program = 0;
    }

    glDeleteShader(vertexShader);
    glDeleteShader(fragmentShader);
    return program;
}
}  // namespace

RhythmGameEngine::RhythmGameEngine(int width, int height) : width_(width), height_(height) {
    fprintf(stderr, "[%s] Constructor called with width=%d, height=%d\n", kTag, width, height);
    
    // Initialize pre-calculated math tables for performance
    initMathTables();
    
    initializeChart();
    fprintf(stderr, "[%s] Chart initialized with %zu notes\n", kTag, chart_.notes.size());
    noteStates_ = std::vector<NoteState>(chart_.notes.size());
    
    // Performance: Reserve memory to avoid reallocations during gameplay
    pendingEvents_.reserve(128);
    tempVertices_.reserve(4096);
    backgroundVertices_.reserve(6);
    
    // Don't initialize GL resources here - wait until OpenGL context is ready
    // initializeGlResources() will be called explicitly after context setup
    program_ = 0; // Mark as uninitialized
    buildBackground();
    updateLaneMetrics();
    fprintf(stderr, "[%s] Constructor completed\n", kTag);
}

RhythmGameEngine::~RhythmGameEngine() {
    releaseGlResources();
}

void RhythmGameEngine::initializeChart() {
    chart_.notes.clear();
    // Basic chart for testing if none provided
    double time = 1.0;
    const double beat = 0.4;
    for (int i = 0; i < 48; ++i) {
        ChartNote note{};
        note.timeSeconds = time;
        note.lane = i % kLaneCount;
        note.type = (i % 7 == 0) ? NoteType::Hold : NoteType::Tap;
        // Add some random swipe notes
        if (i % 5 == 0 && note.type == NoteType::Tap) {
            note.type = NoteType::Swipe;
            int dir = (i / 5) % 4;
            if (dir == 0) note.swipeDirection = SwipeDirection::Up;
            else if (dir == 1) note.swipeDirection = SwipeDirection::Down;
            else if (dir == 2) note.swipeDirection = SwipeDirection::Left;
            else note.swipeDirection = SwipeDirection::Right;
        }

        if (note.type == NoteType::Hold) {
            note.durationSeconds = 0.8 + 0.15 * (i % 3);
        }
        chart_.notes.push_back(note);
        time += beat;
    }
}

void RhythmGameEngine::initializeGlResources() {
    fprintf(stderr, "[%s] initializeGlResources() called\n", kTag);
    const char* vertexShader = R"(
        attribute vec2 aPosition;
        attribute vec4 aColor;
        uniform float uAspectRatio;
        varying vec4 vColor;
        void main() {
            vec2 pos = aPosition;
            pos.x /= uAspectRatio;
            gl_Position = vec4(pos, 0.0, 1.0);
            vColor = aColor;
        }
    )";

    const char* fragmentShader = R"(
        precision mediump float;
        varying vec4 vColor;
        void main() {
            gl_FragColor = vColor;
        }
    )";

    fprintf(stderr, "[%s] Compiling shaders...\n", kTag);
    program_ = buildProgram(vertexShader, fragmentShader);
    if (program_ == 0) {
        fprintf(stderr, "[%s] ❌ ERROR: Failed to build shader program\n", kTag);
        return;
    }
    fprintf(stderr, "[%s] ✅ Shader program built successfully (program_=%u)\n", kTag, program_);

    positionHandle_ = glGetAttribLocation(program_, "aPosition");
    colorHandle_ = glGetAttribLocation(program_, "aColor");
    aspectRatioHandle_ = glGetUniformLocation(program_, "uAspectRatio");

    glGenBuffers(1, &vertexBuffer_);
}

void RhythmGameEngine::releaseGlResources() {
    if (vertexBuffer_ != 0) {
        glDeleteBuffers(1, &vertexBuffer_);
        vertexBuffer_ = 0;
    }
    if (program_ != 0) {
        glDeleteProgram(program_);
        program_ = 0;
    }
}

void RhythmGameEngine::buildBackground() {
    backgroundVertices_.clear();
    addGradientQuad(backgroundVertices_, -1.0f, 1.0f, 1.0f, -1.0f, backgroundTop_, backgroundBottom_);
}

void RhythmGameEngine::resize(int width, int height) {
    width_ = width;
    height_ = height;
    updateLaneMetrics();
}

void RhythmGameEngine::setChart(const ChartData& chart) {
    fprintf(stderr, "[%s] setChart() called with %zu notes\n", kTag, chart.notes.size());
    chart_ = chart;
    for (auto& note : chart_.notes) {
        note.lane = std::max(0, std::min(kLaneCount - 1, note.lane));
        if (note.type == NoteType::Hold && note.durationSeconds <= 0.01) {
            note.type = NoteType::Tap;
            note.durationSeconds = 0.0;
        }
    }
    std::sort(chart_.notes.begin(), chart_.notes.end(),
              [](const ChartNote& a, const ChartNote& b) { return a.timeSeconds < b.timeSeconds; });
    noteStates_ = std::vector<NoteState>(chart_.notes.size());
    rebuildLaneLookups();
    pendingEvents_.clear();
    fprintf(stderr, "[%s] setChart() completed\n", kTag);
}

void RhythmGameEngine::setOptions(const GameOptions& options) {
    fprintf(stderr, "[%s] setOptions() called with travelTimeSeconds=%f\n", kTag, options.travelTimeSeconds);
    options_ = options;
    travelTimeSeconds_ = std::max(0.5f, options.travelTimeSeconds);
    fprintf(stderr, "[%s] setOptions() completed, travelTimeSeconds_=%f\n", kTag, travelTimeSeconds_);
}

void RhythmGameEngine::start() {
    running_ = true;
    currentAudioTimeSeconds_ = 0.0;
    lastUpdateSeconds_ = 0.0;
    hasUpdatedOnce_ = false;
    score_ = 0;
    combo_ = 0;
    maxCombo_ = 0;
    totalAccuracy_ = 0.0f;
    noteCount_ = 0;
    for (auto& state : noteStates_) {
        state = {};
    }
    for (auto& lane : laneVisuals_) {
        lane = {};
    }
    for (auto& cursor : laneNextCursor_) {
        cursor = 0;
    }
    for (auto& count : laneTouchCounts_) {
        count = 0;
    }
    pendingEvents_.clear();
    activeTouches_.clear();
}

void RhythmGameEngine::stop() {
    running_ = false;
}

void RhythmGameEngine::update(double audioTimeSeconds) {
    if (!running_) {
        return;
    }
    const double deltaSeconds = hasUpdatedOnce_ ? (audioTimeSeconds - lastUpdateSeconds_) : 0.0;
    hasUpdatedOnce_ = true;
    lastUpdateSeconds_ = audioTimeSeconds;
    currentAudioTimeSeconds_ = audioTimeSeconds;

    const float dt = static_cast<float>(std::max(0.0, deltaSeconds));
    for (auto& lane : laneVisuals_) {
        lane.hitTimer = std::max(0.0f, lane.hitTimer - dt);
        lane.missTimer = std::max(0.0f, lane.missTimer - dt);
    }

    processMisses();
}

void RhythmGameEngine::render() {
    // Lazy initialization: Initialize GL resources when OpenGL context is ready
    if (program_ == 0) {
        fprintf(stderr, "[%s] render() called but program_ is 0, initializing GL resources...\n", kTag);
        initializeGlResources();
        if (program_ == 0) {
            fprintf(stderr, "[%s] ❌ ERROR: Failed to initialize GL resources, skipping render\n", kTag);
            return; // Failed to initialize, skip rendering
        }
        fprintf(stderr, "[%s] ✅ GL resources initialized, proceeding with render\n", kTag);
    }

    glViewport(0, 0, width_, height_);
    glClearColor(backgroundBottom_.r, backgroundBottom_.g, backgroundBottom_.b, backgroundBottom_.a);
    glClear(GL_COLOR_BUFFER_BIT);

    glUseProgram(program_);
    const float aspectRatio = (height_ > 0) ? (static_cast<float>(width_) / static_cast<float>(height_)) : 1.0f;
    if (aspectRatioHandle_ >= 0) {
        glUniform1f(aspectRatioHandle_, aspectRatio);
    }
    drawBackground();
    
    // Batch all dynamic geometry into one draw call
    tempVertices_.clear();
    
    drawLanes();      // Adds to tempVertices_
    drawHitCircles(); // Adds to tempVertices_
    drawNotes();      // Adds to tempVertices_
    
    // Draw everything except background in one go
    drawVertices(tempVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawBackground() const {
    drawVertices(backgroundVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawLanes() {
    // Note: tempVertices_ is cleared once per frame in render(), not here
    const float top = 1.0f;
    // Extend lanes down to include hit circles with padding
    const float bottom = hitCircleCenterY_ - circleRadius_ - 0.1f;
    const float borderWidth = 0.01f; // Border for lane dividers - more visible

    for (int i = 0; i < kLaneCount; ++i) {
        const auto bounds = laneBounds_[i];
        Color color = laneBaseColor_;
        if (laneVisuals_[i].missTimer > 0.0f) {
            const float t = laneVisuals_[i].missTimer / kMissFlashDuration;
            color = mixColor(color, laneMissColor_, t);
        }
        if (laneVisuals_[i].hitTimer > 0.0f) {
            const float t = laneVisuals_[i].hitTimer / kHighlightDuration;
            // Use hit circle highlight color when tapped
            color = mixColor(color, laneHighlightColor_, t);
        }
        if (laneTouchCounts_[i] > 0) {
            const float holdIntensity = std::min(1.0f, 0.4f + 0.2f * laneTouchCounts_[i]);
            color = mixColor(color, laneHoldColor_, holdIntensity);
        }
        // Draw the lane background
        addSolidQuad(tempVertices_, bounds.first, top, bounds.second, bottom, color);
        
        // Draw left border (except for first lane)
        if (i > 0) {
            addSolidQuad(tempVertices_, bounds.first - borderWidth, top, bounds.first, bottom, laneBorderColor_);
        }
        
        // Draw right border (except for last lane)
        if (i < kLaneCount - 1) {
            addSolidQuad(tempVertices_, bounds.second, top, bounds.second + borderWidth, bottom, laneBorderColor_);
        }
    }
    
    // Note: drawVertices is called once per frame in render() for all tempVertices_
}

void RhythmGameEngine::drawLanePads() {
    tempVertices_.clear();
    const float padTop = hitLineY_ - 0.02f;
    const float padBottom = std::max(-1.0f, padTop - lanePadHeight_);
    for (int i = 0; i < kLaneCount; ++i) {
        auto bounds = laneBounds_[i];
        Color color = mixColor(laneBaseColor_, laneHighlightColor_, 0.25f);
        if (laneVisuals_[i].hitTimer > 0.0f) {
            const float t = laneVisuals_[i].hitTimer / kHighlightDuration;
            color = mixColor(color, laneHighlightColor_, t);
        } else if (laneVisuals_[i].missTimer > 0.0f) {
            const float t = laneVisuals_[i].missTimer / kMissFlashDuration;
            color = mixColor(color, laneMissColor_, t);
        }
        if (laneTouchCounts_[i] > 0) {
            const float holdIntensity = std::min(1.0f, 0.5f + 0.15f * laneTouchCounts_[i]);
            color = mixColor(color, laneHoldColor_, holdIntensity);
        }
        addSolidQuad(tempVertices_, bounds.first, padTop, bounds.second, padBottom, color);
    }
    drawVertices(tempVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawHitLine() {
    tempVertices_.clear();
    const float lineThickness = 0.01f;
    const float top = hitLineY_;
    const float bottom = hitLineY_ - lineThickness;
    // Use scaled lane width to match the actual lane area
    const float aspectRatio = (height_ > 0) ? (static_cast<float>(width_) / static_cast<float>(height_)) : 1.0f;
    const float scaledLaneWidth = laneAreaWidth_ * aspectRatio;
    addSolidQuad(tempVertices_, -scaledLaneWidth * 0.55f, top, scaledLaneWidth * 0.55f, bottom, hitLineColor_);
    drawVertices(tempVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawNotes() {
    // Note: tempVertices_ is cleared once per frame in render(), not here
    const float viewTop = spawnY_ + 0.2f;
    const float viewBottom = hitCircleCenterY_ - 1.2f;

    for (size_t i = 0; i < chart_.notes.size(); ++i) {
        const auto& note = chart_.notes[i];
        const auto& state = noteStates_[i];

        // Culling: Skip if hit fade-out animation is done
        if (state.hit && state.fadeStartSeconds > 0.0) {
            const float elapsed = static_cast<float>(currentAudioTimeSeconds_ - state.fadeStartSeconds);
            if (elapsed > kNoteFadeDuration) {
                continue;
            }
        }

        // Culling: Skip if missed animation is done
        if (state.missed && 
            (currentAudioTimeSeconds_ - state.missTimeSeconds > kNoteFadeDuration)) {
            continue;
        }

        const bool isHold = (note.type == NoteType::Hold);
        const float centerY = timeToY(note.timeSeconds);
        float tailY = centerY;
        if (isHold) {
            tailY = timeToY(note.timeSeconds + note.durationSeconds);
        }

        const float maxY = std::max(centerY, tailY);
        const float minY = std::min(centerY, tailY);
        
        // Culling: Frustum check
        if (maxY < viewBottom) continue; // Passed screen
        if (minY > viewTop) {
            // Because notes are sorted by time, if we see one way above screen, we can stop drawing
            // Optimization: Break early
            break;
        }

        float alpha = 1.0f;
        Color fillColor = noteBodyColor_;
        
        if (note.type == NoteType::Swipe) {
            fillColor = {0.8f, 0.4f, 1.0f, 1.0f}; // Purple for swipes
        } else if (isHold) {
            fillColor = {1.0f, 0.8f, 0.4f, 1.0f}; // Orange for holds
        }

        // Handle hit notes fade-out
        if (state.hit && state.fadeStartSeconds > 0.0) {
            const float elapsed = static_cast<float>(currentAudioTimeSeconds_ - state.fadeStartSeconds);
            if (elapsed <= kNoteFadeDuration) {
                const float t = 1.0f - (elapsed / kNoteFadeDuration);
                alpha = std::max(0.0f, t);
                // Fade to white/highlight color for successful hits
                fillColor = mixColor(fillColor, laneHighlightColor_, 0.5f * (1.0f - t));
            }
        }

        // Handle missed notes fade-out
        if (state.missed) {
            const float elapsed = static_cast<float>(currentAudioTimeSeconds_ - state.missTimeSeconds);
            if (elapsed > kNoteFadeDuration) {
                continue;
            }
            const float t = 1.0f - (elapsed / kNoteFadeDuration);
            alpha = std::max(0.0f, t);
            fillColor = mixColor(fillColor, laneMissColor_, 0.8f);
        }

        if (isHold && state.isHolding && !state.hit && !state.missed) {
            fillColor = mixColor(fillColor, laneHighlightColor_, 0.3f);
        }

        fillColor.a *= alpha;
        Color outlineColor = noteOutlineColor_;
        outlineColor.a *= alpha;

        const float centerX = laneCenters_[note.lane];
        const float outlineRadius = circleRadius_ * 1.1f;

        if (isHold) {
            const float left = centerX - laneWidth_ * 0.35f;
            const float right = centerX + laneWidth_ * 0.35f;
            addSolidQuad(tempVertices_, left, maxY, right, minY, fillColor);
            addCircle(tempVertices_, centerX, tailY, circleRadius_ * 0.8f, fillColor);
        }

        addCircle(tempVertices_, centerX, centerY, outlineRadius, outlineColor);
        addCircle(tempVertices_, centerX, centerY, circleRadius_, fillColor);

        // Draw Arrow for Swipe Notes (fade out with the note)
        if (note.type == NoteType::Swipe) {
            addArrow(tempVertices_, centerX, centerY, circleRadius_ * 0.7f, note.swipeDirection, outlineColor);
        }
    }
    // Note: drawVertices is called once per frame in render() for all tempVertices_
}

void RhythmGameEngine::drawHitCircles() {
    // Note: tempVertices_ is cleared once per frame in render(), not here
    for (int i = 0; i < kLaneCount; ++i) {
        const float centerX = laneCenters_[i];
        
        Color baseColor = hitCircleBase_;
        Color outlineColor = noteOutlineColor_;
        
        // Default scale for the stationary anchor
        float baseScale = 1.0f;

        // --- HANDLE HIT ANIMATION ---
        if (laneVisuals_[i].hitTimer > 0.0f) {
            // t goes from 1.0 (just tapped) down to 0.0 (finished)
            const float t = laneVisuals_[i].hitTimer / kHighlightDuration;
            const float progress = 1.0f - t; // 0.0 -> 1.0

            // 1. THE RIPPLE (The "Fade Out" Effect)
            // Expand from 1.0x to 1.6x size
            const float rippleScale = 1.0f + (0.6f * progress);
            
            // Fade Alpha from 0.8 to 0.0
            Color rippleColor = hitCircleHighlight_;
            rippleColor.a = 0.8f * t;

            // Draw the ripple (on top for punchier effect)
            addCircle(tempVertices_, centerX, hitCircleCenterY_, 
                      circleRadius_ * rippleScale, rippleColor);

            // 2. THE BASE CIRCLE REACTION
            // Flash the base color towards white/highlight
            baseColor = mixColor(baseColor, hitCircleHighlight_, t * 0.5f);
            
            // Slight recoil: Shrink to 90% size immediately, then grow back to 100%
            baseScale = 0.9f + (0.1f * progress);
        } 
        // --- HANDLE MISS ANIMATION ---
        else if (laneVisuals_[i].missTimer > 0.0f) {
            const float t = laneVisuals_[i].missTimer / kMissFlashDuration;
            baseColor = mixColor(baseColor, laneMissColor_, t);
            // Shake effect or slight offset could go here if desired
        }
        
        // --- HANDLE HOLD PRESSURE ---
        if (laneTouchCounts_[i] > 0) {
            const float holdIntensity = std::min(1.0f, 0.6f + 0.2f * laneTouchCounts_[i]);
            baseColor = mixColor(baseColor, laneHoldColor_, holdIntensity);
            // While holding, keep it slightly compressed
            if (laneVisuals_[i].hitTimer <= 0.0f) {
                baseScale = 0.95f;
            }
        }

        // Draw the Stationary Anchor Circle
        // We scale the radius by baseScale to give it that "tactile" feel
        addCircle(tempVertices_, centerX, hitCircleCenterY_, 
                  circleRadius_ * 1.15f * baseScale, outlineColor);
                  
        addCircle(tempVertices_, centerX, hitCircleCenterY_, 
                  circleRadius_ * baseScale, baseColor);
    }
    // Note: drawVertices is called once per frame in render() for all tempVertices_
}

void RhythmGameEngine::addGradientQuad(std::vector<Vertex>& buffer,
                                       float left,
                                       float top,
                                       float right,
                                       float bottom,
                                       const Color& topColor,
                                       const Color& bottomColor) {
    const Vertex v1{left, top, topColor.r, topColor.g, topColor.b, topColor.a};
    const Vertex v2{left, bottom, bottomColor.r, bottomColor.g, bottomColor.b, bottomColor.a};
    const Vertex v3{right, bottom, bottomColor.r, bottomColor.g, bottomColor.b, bottomColor.a};
    const Vertex v4{right, top, topColor.r, topColor.g, topColor.b, topColor.a};

    buffer.insert(buffer.end(), {v1, v2, v3, v1, v3, v4});
}

void RhythmGameEngine::addSolidQuad(std::vector<Vertex>& buffer,
                                    float left,
                                    float top,
                                    float right,
                                    float bottom,
                                    const Color& color) {
    addGradientQuad(buffer, left, top, right, bottom, color, color);
}

void RhythmGameEngine::addCircle(std::vector<Vertex>& buffer,
                                 float centerX,
                                 float centerY,
                                 float radius,
                                 const Color& color,
                                 int segments) {
    if (radius <= 0.0f) {
        return;
    }
    
    // Optimization: Use pre-calculated table for standard segments, fallback to calculation for custom
    const Vertex center{centerX, centerY, color.r, color.g, color.b, color.a};
    
    if (segments == 32 || segments == kCircleSegments) {
        // Use pre-calculated table (faster)
        for (int i = 0; i < kCircleSegments; ++i) {
            const Vertex v0{
                centerX + radius * kUnitCircleTable[i].first,
                centerY + radius * kUnitCircleTable[i].second,
                color.r, color.g, color.b, color.a
            };
            const Vertex v1{
                centerX + radius * kUnitCircleTable[i + 1].first,
                centerY + radius * kUnitCircleTable[i + 1].second,
                color.r, color.g, color.b, color.a
            };
            buffer.push_back(center);
            buffer.push_back(v0);
            buffer.push_back(v1);
        }
    } else {
        // Fallback: Calculate for custom segment count
        segments = std::max(segments, 12);
        const float step = (2.0f * kPi) / static_cast<float>(segments);
        for (int i = 0; i < segments; ++i) {
            const float angle0 = step * static_cast<float>(i);
            const float angle1 = step * static_cast<float>(i + 1);
            const Vertex v0{centerX + radius * std::cos(angle0), centerY + radius * std::sin(angle0),
                            color.r, color.g, color.b, color.a};
            const Vertex v1{centerX + radius * std::cos(angle1), centerY + radius * std::sin(angle1),
                            color.r, color.g, color.b, color.a};
            buffer.push_back(center);
            buffer.push_back(v0);
            buffer.push_back(v1);
        }
    }
}

void RhythmGameEngine::addArrow(std::vector<Vertex>& buffer, float centerX, float centerY, float size, SwipeDirection dir, const Color& color) {
    float angle = 0.0f;
    switch (dir) {
        case SwipeDirection::Up: angle = 0.0f; break;
        case SwipeDirection::Down: angle = kPi; break;
        case SwipeDirection::Left: angle = -kPi * 0.5f; break; // -90 degrees points Left (-X)
        case SwipeDirection::Right: angle = kPi * 0.5f; break; // 90 degrees points Right (+X)
        default: return;
    }

    // Simple triangle arrow
    const float cosA = std::cos(angle);
    const float sinA = std::sin(angle);
    const float cosA90 = std::cos(angle + kPi * 0.5f);
    const float sinA90 = std::sin(angle + kPi * 0.5f);

    // Tip
    const float x1 = centerX + size * sinA;
    const float y1 = centerY + size * cosA;
    // Base left
    const float x2 = centerX - size * 0.5f * sinA + size * 0.5f * sinA90;
    const float y2 = centerY - size * 0.5f * cosA + size * 0.5f * cosA90;
    // Base right
    const float x3 = centerX - size * 0.5f * sinA - size * 0.5f * sinA90;
    const float y3 = centerY - size * 0.5f * cosA - size * 0.5f * cosA90;

    const Vertex v1{x1, y1, color.r, color.g, color.b, color.a};
    const Vertex v2{x2, y2, color.r, color.g, color.b, color.a};
    const Vertex v3{x3, y3, color.r, color.g, color.b, color.a};

    buffer.push_back(v1);
    buffer.push_back(v2);
    buffer.push_back(v3);
}

void RhythmGameEngine::highlightLane(int lane, bool hit) {
    if (lane < 0 || lane >= kLaneCount) {
        return;
    }
    if (hit) {
        laneVisuals_[lane].hitTimer = kHighlightDuration;
    } else {
        laneVisuals_[lane].missTimer = kMissFlashDuration;
    }
}

void RhythmGameEngine::processMisses() {
    // Optimization: Use laneNextCursor_ to avoid checking every note every frame
    for (int lane = 0; lane < kLaneCount; ++lane) {
        auto& cursor = laneNextCursor_[lane];
        const auto& indices = laneNoteIndices_[lane];
        
        // Only check notes starting from the cursor
        for (size_t i = cursor; i < indices.size(); ++i) {
            size_t noteIdx = indices[i];
            const auto& note = chart_.notes[noteIdx];
            auto& state = noteStates_[noteIdx];
            
            if (state.hit || state.missed) continue;
            
            // If we find a note in the future, we can stop checking this lane
            if (note.timeSeconds > currentAudioTimeSeconds_ + missWindow_) break;
            
            if (note.type == NoteType::Hold) {
            if (!state.isHolding) {
                if (currentAudioTimeSeconds_ - note.timeSeconds > missWindow_) {
                    state.missed = true;
                    state.missTimeSeconds = currentAudioTimeSeconds_;
                    combo_ = 0;
                    highlightLane(note.lane, false);
                    totalAccuracy_ += 0.0f;
                    noteCount_++;
                    enqueueJudgement(JudgementType::Miss, note.lane, note.timeSeconds, currentAudioTimeSeconds_,
                                     currentAudioTimeSeconds_ - note.timeSeconds, 0.0f);
                    advanceLaneCursor(note.lane);
                }
            } else {
                const double releaseTarget = (state.holdReleaseTargetSeconds > 0.0)
                                                  ? state.holdReleaseTargetSeconds
                                                  : (note.timeSeconds + note.durationSeconds);
                const int pointerId = state.holdingPointerId;
                const bool pointerActive = (pointerId >= 0) && (activeTouches_.find(pointerId) != activeTouches_.end());
                if (pointerActive && currentAudioTimeSeconds_ >= releaseTarget) {
                    handleHoldRelease(static_cast<int>(noteIdx), pointerId, currentAudioTimeSeconds_);
                    auto touchIt = activeTouches_.find(pointerId);
                    if (touchIt != activeTouches_.end()) {
                        touchIt->second.holdActive = false;
                        touchIt->second.holdNoteIndex = -1;
                        touchIt->second.processed = false;
                    }
                } else if (currentAudioTimeSeconds_ > releaseTarget + missWindow_) {
                    // Gameplay Fix: Only miss if held WAY too long (lenient release)
                    // Allow holding past the end (standard rhythm game behavior)
                    state.isHolding = false;
                    state.holdingPointerId = -1;
                    state.missed = true;
                    state.missTimeSeconds = currentAudioTimeSeconds_;
                    combo_ = 0;
                    highlightLane(note.lane, false);
                    totalAccuracy_ += 0.0f;
                    noteCount_++;
                    enqueueJudgement(JudgementType::Miss, note.lane, releaseTarget, currentAudioTimeSeconds_,
                                     currentAudioTimeSeconds_ - releaseTarget, 0.0f);
                    advanceLaneCursor(note.lane);

                    if (pointerId >= 0) {
                        auto touchIt = activeTouches_.find(pointerId);
                        if (touchIt != activeTouches_.end()) {
                            touchIt->second.holdActive = false;
                            touchIt->second.holdNoteIndex = -1;
                            touchIt->second.processed = false;
                        }
                    }
                }
            }
            continue;
        }

        // Tap/Swipe miss
        if (currentAudioTimeSeconds_ - note.timeSeconds > missWindow_) {
            state.missed = true;
            state.missTimeSeconds = currentAudioTimeSeconds_;
            combo_ = 0;
            highlightLane(note.lane, false);
            // Track missed notes with 0% accuracy
            totalAccuracy_ += 0.0f;
            noteCount_++;
            enqueueJudgement(JudgementType::Miss, note.lane, note.timeSeconds, currentAudioTimeSeconds_,
                             currentAudioTimeSeconds_ - note.timeSeconds, 0.0f);
            advanceLaneCursor(note.lane);
        }
        }
    }
}

float RhythmGameEngine::timeToY(double noteTime) const {
    const double relative = noteTime - currentAudioTimeSeconds_;
    const float travelDistance = spawnY_ - hitCircleCenterY_;
    return hitCircleCenterY_ + static_cast<float>((relative / travelTimeSeconds_) * travelDistance);
}

int RhythmGameEngine::pickLaneFromX(float normalizedX) const {
    for (int i = 0; i < static_cast<int>(laneBounds_.size()); ++i) {
        if (normalizedX >= laneBounds_[i].first && normalizedX <= laneBounds_[i].second) {
            return i;
        }
    }
    return -1;
}

float RhythmGameEngine::overlapRatio(float distance) const {
    const float radius = circleRadius_;
    if (radius <= 0.0f) {
        return 0.0f;
    }
    const float r = radius;
    const float clamped = std::max(0.0f, std::min(distance, r * 2.0f));
    if (clamped <= 0.0f) {
        return 1.0f;
    }
    if (clamped >= r * 2.0f) {
        return 0.0f;
    }
    const float term1 = 2.0f * r * r * std::acos(clamped / (2.0f * r));
    const float term2 = 0.5f * clamped * std::sqrt(std::max(0.0f, 4.0f * r * r - clamped * clamped));
    const float overlapArea = term1 - term2;
    const float circleArea = kPi * r * r;
    return overlapArea / circleArea;
}

void RhythmGameEngine::drawVertices(const std::vector<Vertex>& vertices, GLenum mode) const {
    if (vertices.empty() || program_ == 0 || vertexBuffer_ == 0) {
        return;
    }

    glBindBuffer(GL_ARRAY_BUFFER, vertexBuffer_);
    glBufferData(GL_ARRAY_BUFFER, vertices.size() * sizeof(Vertex), vertices.data(), GL_DYNAMIC_DRAW);
    glEnableVertexAttribArray(positionHandle_);
    glVertexAttribPointer(positionHandle_, 2, GL_FLOAT, GL_FALSE, sizeof(Vertex), reinterpret_cast<void*>(0));
    glEnableVertexAttribArray(colorHandle_);
    glVertexAttribPointer(colorHandle_, 4, GL_FLOAT, GL_FALSE, sizeof(Vertex), reinterpret_cast<void*>(sizeof(float) * 2));
    glDrawArrays(mode, 0, static_cast<GLsizei>(vertices.size()));
    glDisableVertexAttribArray(positionHandle_);
    glDisableVertexAttribArray(colorHandle_);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
}

float RhythmGameEngine::getAverageAccuracy() const {
    if (noteCount_ == 0) {
        return 0.0f;
    }
    return (totalAccuracy_ / static_cast<float>(noteCount_)) * 100.0f;
}

bool RhythmGameEngine::isFinished() const {
    if (chart_.notes.empty()) {
        return false; // Or true if empty chart means finished immediately
    }
    // Get the last note's time (assuming sorted)
    const double lastNoteTime = chart_.notes.back().timeSeconds;
    // Add some buffer (e.g. 2 seconds) after the last note
    return currentAudioTimeSeconds_ > (lastNoteTime + 2.0);
}

void RhythmGameEngine::updateLaneMetrics() {
    laneBounds_.clear();
    laneCenters_.clear();
    // Scale lane area width by aspect ratio to account for shader transformation
    // The shader divides X by aspectRatio, so we need to scale down for portrait screens
    const float aspectRatio = (height_ > 0) ? (static_cast<float>(width_) / static_cast<float>(height_)) : 1.0f;
    const float scaledLaneWidth = laneAreaWidth_ * aspectRatio;
    const float totalWidth = scaledLaneWidth;
    laneWidth_ = (totalWidth - laneSpacing_ * (kLaneCount - 1)) / kLaneCount;
    const float start = -totalWidth * 0.5f;
    for (int i = 0; i < kLaneCount; ++i) {
        const float left = start + i * (laneWidth_ + laneSpacing_);
        const float right = left + laneWidth_;
        laneBounds_.push_back({left, right});
        laneCenters_.push_back((left + right) * 0.5f);
    }
    circleRadius_ = laneWidth_ * 0.35f;
    // Position hit circles at the hit line, centered on the lanes
    hitCircleCenterY_ = hitLineY_;
}

void RhythmGameEngine::onInput(int action, int pointerId, float x, float y, double timeSeconds) {
    if (!running_ || width_ <= 0 || height_ <= 0) {
        return;
    }

    // Normalize X coordinate and account for aspect ratio transformation in shader
    // The shader divides X by aspectRatio, so we need to multiply by aspectRatio here
    const float aspectRatio = static_cast<float>(width_) / static_cast<float>(height_);
    const float normalizedX = ((x / static_cast<float>(width_)) * 2.0f - 1.0f) * aspectRatio;
    // Normalize Y: 0 (top) to height (bottom) -> 1.0 to -1.0
    const float normalizedY = 1.0f - (y / static_cast<float>(height_)) * 2.0f;

    if (action == 0) { // ACTION_DOWN
        TouchState touch{normalizedX, normalizedY, timeSeconds, false};
        touch.lane = pickLaneFromX(normalizedX);
        if (touch.lane < 0) {
            combo_ = 0;
        } else {
            laneTouchCounts_[touch.lane] += 1;
            const int holdIndex = handleTap(touch.lane, timeSeconds, normalizedX, normalizedY, pointerId);
            if (holdIndex >= 0) {
                touch.holdNoteIndex = holdIndex;
                touch.holdActive = true;
                touch.processed = true;
            }
        }
        activeTouches_[pointerId] = touch;
    } else if (action == 1) { // ACTION_UP
        auto it = activeTouches_.find(pointerId);
        if (it != activeTouches_.end()) {
            if (it->second.holdActive && it->second.holdNoteIndex >= 0) {
                handleHoldRelease(it->second.holdNoteIndex, pointerId, timeSeconds);
            }
            if (it->second.lane >= 0) {
                laneTouchCounts_[it->second.lane] = std::max(0, laneTouchCounts_[it->second.lane] - 1);
            }
            activeTouches_.erase(it);
        }
    } else if (action == 2) { // ACTION_MOVE
        auto it = activeTouches_.find(pointerId);
        if (it != activeTouches_.end()) {
            TouchState& state = it->second;
            if (!state.processed) {
                const float dx = normalizedX - state.startX;
                const float dy = normalizedY - state.startY;
                const float dist = std::sqrt(dx * dx + dy * dy);
                if (dist > minSwipeDistance_) {
                    const int lane = (state.lane >= 0) ? state.lane : pickLaneFromX(state.startX);
                    if (lane >= 0) {
                        handleSwipe(lane, timeSeconds, state.startX, state.startY, normalizedX, normalizedY);
                    }
                    state.processed = true;
                }
            }
        }
    }
}

int RhythmGameEngine::handleTap(int lane, double timeSeconds, float x, float y, int pointerId) {
    if (lane < 0 || lane >= kLaneCount) return -1;

    // Optimization: Only check notes in the relevant lane starting from cursor
    const auto& indices = laneNoteIndices_[lane];
    size_t startCursor = laneNextCursor_[lane];
    
    size_t bestIndex = chart_.notes.size();
    float bestCoverage = 0.0f;
    float bestDistance = 10.0f;

    for (size_t i = startCursor; i < indices.size(); ++i) {
        size_t noteIdx = indices[i];
        const auto& note = chart_.notes[noteIdx];
        auto& state = noteStates_[noteIdx];

        // Break early if note is too far in future
        if (note.timeSeconds > timeSeconds + missWindow_) break;

        // Only check for Tap or Hold notes on touch down
        if (state.hit || state.missed || state.isHolding || note.type == NoteType::Swipe) {
            continue;
        }
        const float centerY = timeToY(note.timeSeconds);
        const float distance = std::fabs(centerY - hitCircleCenterY_);
        const float coverage = overlapRatio(distance);
        if (coverage < kMinSelectionCoverage) {
            continue;
        }
        if (coverage > bestCoverage || (std::abs(coverage - bestCoverage) < 1e-3f && distance < bestDistance)) {
            bestCoverage = coverage;
            bestDistance = distance;
            bestIndex = noteIdx;
        }
    }

    if (bestIndex == chart_.notes.size()) {
        highlightLane(lane, false);
        combo_ = 0;
        return -1;
    }

    auto& state = noteStates_[bestIndex];
    const auto& note = chart_.notes[bestIndex];

    if (bestCoverage < minimumTapCoverage_) {
        state.hit = false;
        state.missed = true;
        state.missTimeSeconds = timeSeconds;
        highlightLane(lane, false);
        combo_ = 0;
        totalAccuracy_ += bestCoverage;
        noteCount_++;
        enqueueJudgement(JudgementType::Miss, lane, note.timeSeconds, timeSeconds, timeSeconds - note.timeSeconds, bestCoverage);
        advanceLaneCursor(lane);
        return -1;
    }

    if (note.type == NoteType::Hold) {
        state.isHolding = true;
        state.holdStartSeconds = timeSeconds;
        state.holdReleaseTargetSeconds = note.timeSeconds + note.durationSeconds;
        state.holdStartCoverage = bestCoverage;
        state.holdingPointerId = pointerId;
        highlightLane(lane, true);
        return static_cast<int>(bestIndex);
    }

    JudgementType resultType = JudgementType::Miss;
    bool isSuccessfulHit = false;
    if (bestCoverage >= perfectCoverageMin_) {
        resultType = JudgementType::Perfect;
        isSuccessfulHit = true;
        score_ += 300;
    } else if (bestCoverage >= greatCoverageMin_) {
        resultType = JudgementType::Great;
        isSuccessfulHit = true;
        score_ += 200;
    } else if (bestCoverage >= goodCoverageMin_) {
        resultType = JudgementType::Good;
        isSuccessfulHit = true;
        score_ += 100;
    } else if (bestCoverage >= okayCoverageMin_) {
        resultType = JudgementType::Okay;
        isSuccessfulHit = true;
        score_ += 50;
    }

    if (isSuccessfulHit) {
        state.hit = true;
        state.missed = false;
        state.fadeStartSeconds = timeSeconds;
        highlightLane(lane, true);
        combo_ += 1;
        maxCombo_ = std::max(maxCombo_, combo_);
    } else {
        state.hit = false;
        state.missed = true;
        state.missTimeSeconds = timeSeconds;
        highlightLane(lane, false);
        combo_ = 0;
    }

    const double signedDelta = timeSeconds - note.timeSeconds;
    totalAccuracy_ += bestCoverage;
    noteCount_++;
    enqueueJudgement(resultType, lane, note.timeSeconds, timeSeconds, signedDelta, bestCoverage);
    advanceLaneCursor(lane);
    return -1;
}

void RhythmGameEngine::handleSwipe(int lane, double timeSeconds, float startX, float startY, float endX, float endY) {
    if (lane < 0 || lane >= kLaneCount) return;
    
    const float dx = endX - startX;
    const float dy = endY - startY;

    // Optimization: Only check notes in the relevant lane starting from cursor
    const auto& indices = laneNoteIndices_[lane];
    size_t startCursor = laneNextCursor_[lane];
    
    size_t bestIndex = chart_.notes.size();
    float bestCoverage = 0.0f;
    float bestDistance = 10.0f;

    // Allow +/- 60 degrees tolerance (tan(60) approx 1.732)
    // This allows diagonal swipes to register for both adjacent directions
    const float kSwipeToleranceRatio = 1.732f;

    for (size_t i = startCursor; i < indices.size(); ++i) {
        size_t noteIdx = indices[i];
        const auto& note = chart_.notes[noteIdx];
        auto& state = noteStates_[noteIdx];
        
        // Break early if note is too far in future
        if (note.timeSeconds > timeSeconds + missWindow_) break;
        
        // Only check for Swipe notes
        if (state.hit || state.missed || note.type != NoteType::Swipe) {
            continue;
        }
        const float centerY = timeToY(note.timeSeconds);
        const float distance = std::fabs(centerY - hitCircleCenterY_);
        const float coverage = overlapRatio(distance);
        
        if (coverage < kMinSelectionCoverage) {
            continue;
        }

        // Check if input matches note direction with tolerance
        bool directionMatch = false;
        switch (note.swipeDirection) {
            case SwipeDirection::Right:
                if (dx > 0 && std::abs(dy) < dx * kSwipeToleranceRatio) directionMatch = true;
                break;
            case SwipeDirection::Left:
                if (dx < 0 && std::abs(dy) < -dx * kSwipeToleranceRatio) directionMatch = true;
                break;
            case SwipeDirection::Up:
                if (dy > 0 && std::abs(dx) < dy * kSwipeToleranceRatio) directionMatch = true;
                break;
            case SwipeDirection::Down:
                if (dy < 0 && std::abs(dx) < -dy * kSwipeToleranceRatio) directionMatch = true;
                break;
            default:
                break;
        }

        if (!directionMatch) {
            continue;
        }

        if (coverage > bestCoverage || (std::abs(coverage - bestCoverage) < 1e-3f && distance < bestDistance)) {
            bestCoverage = coverage;
            bestDistance = distance;
            bestIndex = noteIdx;
        }
    }

    if (bestIndex == chart_.notes.size()) {
        return; // Swipes that miss just don't register as anything
    }

    auto& state = noteStates_[bestIndex];
    const auto& note = chart_.notes[bestIndex];

    // Swipes are generally lenient on timing if direction is correct, but let's apply same thresholds
    if (bestCoverage < minimumTapCoverage_) {
        // Too early/late
        return; 
    }

    JudgementType resultType = JudgementType::Miss;
    bool isSuccessfulHit = false;
    if (bestCoverage >= perfectCoverageMin_) {
        resultType = JudgementType::Perfect;
        isSuccessfulHit = true;
        score_ += 300;
    } else if (bestCoverage >= greatCoverageMin_) {
        resultType = JudgementType::Great;
        isSuccessfulHit = true;
        score_ += 200;
    } else if (bestCoverage >= goodCoverageMin_) {
        resultType = JudgementType::Good;
        isSuccessfulHit = true;
        score_ += 100;
    } else if (bestCoverage >= okayCoverageMin_) {
        resultType = JudgementType::Okay;
        isSuccessfulHit = true;
        score_ += 50;
    }

    if (isSuccessfulHit) {
        state.hit = true;
        state.missed = false;
        state.fadeStartSeconds = timeSeconds;
        highlightLane(lane, true);
        combo_ += 1;
        maxCombo_ = std::max(maxCombo_, combo_);
        
        const double signedDelta = timeSeconds - note.timeSeconds;
        totalAccuracy_ += bestCoverage;
        noteCount_++;
        
        // Determine dominant direction for debug purposes
        SwipeDirection debugDir = SwipeDirection::None;
        if (std::abs(dx) > std::abs(dy)) {
            debugDir = (dx > 0) ? SwipeDirection::Right : SwipeDirection::Left;
        } else {
            debugDir = (dy > 0) ? SwipeDirection::Up : SwipeDirection::Down;
        }
        
        enqueueJudgement(resultType, lane, note.timeSeconds, timeSeconds, signedDelta, bestCoverage, debugDir);
        advanceLaneCursor(lane);
    }
}

void RhythmGameEngine::handleHoldRelease(int noteIndex, int pointerId, double timeSeconds) {
    if (noteIndex < 0 || noteIndex >= static_cast<int>(chart_.notes.size())) {
        return;
    }
    auto& state = noteStates_[noteIndex];
    const auto& note = chart_.notes[noteIndex];
    if (!state.isHolding || state.holdingPointerId != pointerId) {
        return;
    }

    state.isHolding = false;
    state.holdingPointerId = -1;

    const double releaseTarget = (state.holdReleaseTargetSeconds > 0.0)
                                     ? state.holdReleaseTargetSeconds
                                     : (note.timeSeconds + note.durationSeconds);
    const double signedDelta = timeSeconds - releaseTarget;
    
    // Gameplay Fix: Lenient Release
    // If released AFTER target, or within missWindow before target => Perfect
    // If released WAY too early => Miss
    bool validRelease = false;
    if (timeSeconds >= releaseTarget) {
        validRelease = true; // Held long enough (or past end) - Perfect
    } else if (releaseTarget - timeSeconds < missWindow_) {
        validRelease = true; // Released slightly early but within window - Perfect
    }
    
    if (validRelease) {
        // Successful release - use best coverage (start or perfect)
        const float finalCoverage = std::max(state.holdStartCoverage, perfectCoverageMin_);
        state.hit = true;
        state.missed = false;
        state.fadeStartSeconds = timeSeconds;
        highlightLane(note.lane, true);
        combo_ += 1;
        maxCombo_ = std::max(maxCombo_, combo_);
        score_ += 300;
        totalAccuracy_ += finalCoverage;
        noteCount_++;
        enqueueJudgement(JudgementType::Perfect, note.lane, releaseTarget, timeSeconds, signedDelta, finalCoverage);
        advanceLaneCursor(note.lane);
        return;
    }

    // Released too early - Miss
    state.hit = false;
    state.missed = true;
    state.missTimeSeconds = timeSeconds;
    highlightLane(note.lane, false);
    combo_ = 0;
    totalAccuracy_ += 0.0f;
    noteCount_++;
    enqueueJudgement(JudgementType::Miss, note.lane, releaseTarget, timeSeconds, signedDelta, 0.0f);
    advanceLaneCursor(note.lane);
}

void RhythmGameEngine::enqueueJudgement(JudgementType type,
                                        int lane,
                                        double noteTime,
                                        double inputTime,
                                        double delta,
                                        float coverage,
                                        SwipeDirection detectedDirection) {
    pendingEvents_.push_back(JudgementEvent{type, lane, noteTime, inputTime, delta, coverage, detectedDirection});
    constexpr size_t kMaxEvents = 128;
    if (pendingEvents_.size() > kMaxEvents) {
        pendingEvents_.erase(pendingEvents_.begin(),
                             pendingEvents_.begin() + static_cast<long>(pendingEvents_.size() - kMaxEvents));
    }
}

int RhythmGameEngine::pollEvents(JudgementEvent* out, int maxEvents) {
    if (!out || maxEvents <= 0 || pendingEvents_.empty()) {
        return 0;
    }
    
    const int available = static_cast<int>(pendingEvents_.size());
    const int toCopy = std::min(maxEvents, available);
    
    // Memcpy is faster than loop for POD types
    std::memcpy(out, pendingEvents_.data(), toCopy * sizeof(JudgementEvent));
    
    // If we consumed everything, just clear (fast)
    if (toCopy == available) {
        pendingEvents_.clear();
    } else {
        // If we only consumed part, we still have to shift,
        // but this case happens rarely if maxEvents is large enough
        pendingEvents_.erase(pendingEvents_.begin(), pendingEvents_.begin() + toCopy);
    }
    return toCopy;
}

void RhythmGameEngine::rebuildLaneLookups() {
    for (auto& list : laneNoteIndices_) {
        list.clear();
    }
    for (size_t i = 0; i < chart_.notes.size(); ++i) {
        int lane = chart_.notes[i].lane;
        laneNoteIndices_[lane].push_back(i);
    }
    for (auto& cursor : laneNextCursor_) {
        cursor = 0;
    }
}

void RhythmGameEngine::advanceLaneCursor(int lane) {
    if (lane < 0 || lane >= kLaneCount) {
        return;
    }
    auto& cursor = laneNextCursor_[lane];
    auto& laneList = laneNoteIndices_[lane];
    while (cursor < laneList.size()) {
        size_t noteIndex = laneList[cursor];
        const auto& state = noteStates_[noteIndex];
        if (!state.hit && !state.missed) {
            break;
        }
        ++cursor;
    }
}


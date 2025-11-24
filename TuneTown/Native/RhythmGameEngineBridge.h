#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, RhythmGameJudgementType) {
    RhythmGameJudgementTypePerfect = 4,
    RhythmGameJudgementTypeGreat = 3,
    RhythmGameJudgementTypeGood = 2,
    RhythmGameJudgementTypeOkay = 1,
    RhythmGameJudgementTypeMiss = 0
};

typedef NS_ENUM(NSInteger, RhythmGameSwipeDirection) {
    RhythmGameSwipeDirectionNone = 0,
    RhythmGameSwipeDirectionUp = 1,
    RhythmGameSwipeDirectionDown = 2,
    RhythmGameSwipeDirectionLeft = 3,
    RhythmGameSwipeDirectionRight = 4
};

@interface RhythmGameJudgementEvent : NSObject
@property (nonatomic, assign) RhythmGameJudgementType type;
@property (nonatomic, assign) NSInteger lane;
@property (nonatomic, assign) double noteTimeSeconds;
@property (nonatomic, assign) double inputTimeSeconds;
@property (nonatomic, assign) double deltaSeconds;
@property (nonatomic, assign) float coverage;
@property (nonatomic, assign) RhythmGameSwipeDirection detectedDirection;
@end

@interface RhythmGameEngineBridge : NSObject

- (instancetype)initWithWidth:(int)width height:(int)height;
- (void)resizeWithWidth:(int)width height:(int)height;

- (void)setChartWithTimes:(NSArray<NSNumber *> *)times
                     lanes:(NSArray<NSNumber *> *)lanes
                     types:(NSArray<NSNumber *> *)types
                 durations:(NSArray<NSNumber *> *)durations
                directions:(NSArray<NSNumber *> *)directions;

- (void)setOptionsWithTravelTimeSeconds:(float)travelTimeSeconds;
- (void)start;
- (void)stop;
- (void)restart;

- (void)updateWithAudioTimeSeconds:(double)audioTimeSeconds;
- (void)render;

- (void)onInputWithAction:(int)action
                pointerId:(int)pointerId
                        x:(float)x
                        y:(float)y
            timeSeconds:(double)timeSeconds;

- (NSArray<RhythmGameJudgementEvent *> *)pollEvents;
- (float)getAverageAccuracy;
- (BOOL)isFinished;

@end

NS_ASSUME_NONNULL_END


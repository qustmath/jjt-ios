import SwiftUI

// MARK: - 学园占位页（票 42 已替换教室页；课程播放页占位壳由票 43 替换内容）

/// 课程播放页占位壳；票 43 将在此接入视频播放、付费解锁与收藏
struct AcademyCoursePlayerView: View {

    let courseId: Int64
    var onBack: (() -> Void)? = nil

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                QuizTopBar(title: "课程播放", subtitle: "PLAY", onBack: onBack)
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                Spacer(minLength: 0)
                Text("课程播放页面建设中")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.4))
                Spacer(minLength: 0)
            }
        }
        .jjtPageGestures()
    }
}

/// 课程收藏页占位壳；票 43 将在此接入收藏列表与筛选
struct CourseFavoritesView: View {

    var onBack: (() -> Void)? = nil

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                QuizTopBar(title: "课程收藏", subtitle: "FAVORITES", onBack: onBack)
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                Spacer(minLength: 0)
                Text("课程收藏页面建设中")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.4))
                Spacer(minLength: 0)
            }
        }
        .jjtPageGestures()
    }
}

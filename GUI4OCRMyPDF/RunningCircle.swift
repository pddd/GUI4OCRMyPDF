//
//  RunningCircle.swift
//  GUI4OCRMyPDF
//
//  Created by Przemyslaw Dul on 01.01.23.
//

import SwiftUI

struct RunningCircle: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rotationAngle = 0.0
    
    var body: some View {
        Circle()
            .trim(from: 0, to: 0.7)
            .stroke(.blue, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .rotationEffect(Angle(degrees: rotationAngle))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 2).repeatForever(autoreverses: false)) {
                    rotationAngle = 360
                }
            }
    }
}

struct RunningCircle_Previews: PreviewProvider {
    static var previews: some View {
        VStack {
            RunningCircle()
            
        }.padding()
            .frame(height: 50)
        
    }
}

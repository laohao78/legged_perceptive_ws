#!/usr/bin/env python3
"""Filter /cmd_vel -> /cmd_vel_relay.

rqt_robot_steering publishes its slider values continuously, including zero.
The goal-based target publisher also listens on cmd_vel; a continuous zero
would immediately overwrite a /move_base_simple/goal trajectory.

This relay forwards non-zero commands and suppresses the constant zero stream.
A single zero is forwarded after a real command, so returning the rqt sliders
to zero still stops the robot.
"""
import rospy
from geometry_msgs.msg import Twist


class CmdVelRelay:
    def __init__(self):
        self.pub = rospy.Publisher('/cmd_vel_relay', Twist, queue_size=10)
        self.active = False
        rospy.Subscriber('/cmd_vel', Twist, self.cb)

    def cb(self, msg):
        moving = (abs(msg.linear.x) + abs(msg.linear.y) + abs(msg.linear.z) +
                  abs(msg.angular.x) + abs(msg.angular.y) + abs(msg.angular.z)) > 1e-3
        if moving:
            self.active = True
            self.pub.publish(msg)
        elif self.active:
            self.active = False
            self.pub.publish(Twist())  # one stop message


if __name__ == '__main__':
    rospy.init_node('cmd_vel_relay')
    CmdVelRelay()
    rospy.spin()
